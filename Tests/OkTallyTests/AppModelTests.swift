// Tests/OkTallyTests/AppModelTests.swift
import XCTest
@testable import OkTally

@MainActor
final class AppModelTests: XCTestCase {
    /// Simula a janela entre `Scheduler.onResult(.success)` e `storage.save(snapshot)`:
    /// o modelo já tem a leitura atual, mas a consulta de histórico ainda não a enxerga.
    private final class ForecastHistoryLagStorage: StorageManaging {
        private let latest: ProviderSnapshot
        private let historicalSnapshots: [ProviderSnapshot]

        init(latest: ProviderSnapshot, historicalSnapshots: [ProviderSnapshot]) {
            self.latest = latest
            self.historicalSnapshots = historicalSnapshots
        }

        func save(_ snapshot: ProviderSnapshot) throws {}

        func latestSnapshot(providerId: String) throws -> ProviderSnapshot? {
            latest.providerId == providerId ? latest : nil
        }

        func snapshots(providerId: String, since: Date) throws -> [ProviderSnapshot] {
            historicalSnapshots.filter {
                $0.providerId == providerId && $0.fetchedAt >= since
            }
        }

        func prune(olderThan cutoff: Date) throws {}
        func deleteSnapshots(providerId: String) throws {}
    }

    private final class ForecastReadFailingStorage: StorageManaging {
        var snapshotsByProvider: [String: [ProviderSnapshot]] = [:]
        var shouldFailSnapshotsRead = false

        func save(_ snapshot: ProviderSnapshot) throws {
            snapshotsByProvider[snapshot.providerId, default: []].append(snapshot)
        }

        func latestSnapshot(providerId: String) throws -> ProviderSnapshot? {
            snapshotsByProvider[providerId]?.last
        }

        func snapshots(providerId: String, since: Date) throws -> [ProviderSnapshot] {
            if shouldFailSnapshotsRead { throw FakeError.boom }
            return (snapshotsByProvider[providerId] ?? []).filter { $0.fetchedAt >= since }
        }

        func prune(olderThan cutoff: Date) throws {}
        func deleteSnapshots(providerId: String) throws {}
    }

    private let forecastHour: TimeInterval = 3_600

    private func renewableForecastSnapshots(
        providerId: String = "claude",
        now: Date
    ) -> [ProviderSnapshot] {
        let resetAt = now.addingTimeInterval(72 * forecastHour)
        return [(-6.0, 10.0), (-5, 15), (-4, 20), (-3, 25), (-2, 30), (0, 40)].map { hoursAgo, used in
            ProviderSnapshot(
                providerId: providerId,
                fetchedAt: now.addingTimeInterval(hoursAgo * forecastHour),
                quotas: [
                    QuotaWindow(
                        label: "weekly",
                        shape: .periodicCounter(used: used, limit: 100, resetAt: resetAt),
                        renewalCadence: .weekly
                    )
                ],
                usageDetail: nil
            )
        }
    }

    private func forecastScheduler(registry: PluginRegistry, storage: StorageManaging) -> Scheduler {
        Scheduler(
            registry: registry,
            storage: storage,
            alertEngine: AlertEngine(),
            alertDispatcher: AlertDispatcher(sender: FakeNotificationSender())
        )
    }

    private func waitForForecast(
        _ id: ForecastWindowID,
        in model: AppModel,
        matching predicate: @escaping (UsageForecast) -> Bool = { _ in true }
    ) async -> UsageForecast? {
        for _ in 0..<100 {
            if let forecast = model.forecastsByWindow[id], predicate(forecast) {
                return forecast
            }
            await Task.yield()
        }
        return nil
    }

    func test_refreshNow_populatesSnapshotsAndErrors() async {
        let good = FakeUsageProvider(id: "openrouter", displayName: "OpenRouter")
        good.snapshotToReturn = ProviderSnapshot(providerId: "openrouter", fetchedAt: Date(), quotas: [], usageDetail: nil)
        let bad = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        bad.errorToThrow = FakeError.boom
        let registry = PluginRegistry()
        registry.register(good)
        registry.register(bad)
        let scheduler = Scheduler(
            registry: registry,
            storage: FakeStorage(),
            alertEngine: AlertEngine(),
            alertDispatcher: AlertDispatcher(sender: FakeNotificationSender())
        )
        let model = AppModel(registry: registry, scheduler: scheduler)

        await model.refreshNow()

        XCTAssertNotNil(model.snapshotsByProvider["openrouter"])
        XCTAssertNotNil(model.errorsByProvider["claude"])
    }

    /// IMPORTANT 5 regression: a provider that simply hasn't been configured yet (the
    /// common first-launch state for all 8 providers) must classify as `.notConfigured`,
    /// not the generic `.error` bucket the card renders in red.
    func test_refreshNow_unconfiguredProvider_classifiesAsNotConfigured() async {
        let unconfigured = FakeUsageProvider(id: "openrouter", displayName: "OpenRouter")
        unconfigured.isAuthenticatedResult = false
        let registry = PluginRegistry()
        registry.register(unconfigured)
        let scheduler = Scheduler(
            registry: registry,
            storage: FakeStorage(),
            alertEngine: AlertEngine(),
            alertDispatcher: AlertDispatcher(sender: FakeNotificationSender())
        )
        let model = AppModel(registry: registry, scheduler: scheduler)

        await model.refreshNow()

        XCTAssertEqual(model.errorKindByProvider["openrouter"], .notConfigured)
    }

    private func makeModel(defaults: UserDefaults) -> AppModel {
        let registry = PluginRegistry()
        let scheduler = Scheduler(
            registry: registry,
            storage: FakeStorage(),
            alertEngine: AlertEngine(),
            alertDispatcher: AlertDispatcher(sender: FakeNotificationSender())
        )
        return AppModel(registry: registry, scheduler: scheduler, defaults: defaults)
    }

    private func freshDefaults(_ name: String) -> UserDefaults {
        let defaults = UserDefaults.forTest()
        return defaults
    }

    /// Persistence regression: a relaunch must come up showing the last usage each
    /// provider reported, not "Carregando…" (or an error) with no numbers.
    func test_init_seedsSnapshotsFromPersistedStorage() throws {
        let provider = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        let registry = PluginRegistry()
        registry.register(provider)
        let storage = FakeStorage()
        let persisted = ProviderSnapshot(
            providerId: "claude",
            fetchedAt: Date(timeIntervalSince1970: 1_000_000),
            quotas: [QuotaWindow(label: "5h", shape: .rollingWindow(used: 40, limit: 100, windowStart: Date(), resetAt: Date()))],
            usageDetail: nil
        )
        try storage.save(persisted)
        let scheduler = Scheduler(
            registry: registry,
            storage: storage,
            alertEngine: AlertEngine(),
            alertDispatcher: AlertDispatcher(sender: FakeNotificationSender())
        )

        let model = AppModel(registry: registry, scheduler: scheduler, storage: storage)

        XCTAssertEqual(model.snapshotsByProvider["claude"], persisted)
    }

    /// A failed refresh records the error but must NOT clear the snapshot already on
    /// screen — the popover keeps showing the last good usage alongside the error.
    func test_failedRefresh_keepsPreviousSnapshot() async throws {
        let provider = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        provider.errorToThrow = FakeError.boom
        let registry = PluginRegistry()
        registry.register(provider)
        let storage = FakeStorage()
        let persisted = ProviderSnapshot(
            providerId: "claude",
            fetchedAt: Date(timeIntervalSince1970: 1_000_000),
            quotas: [QuotaWindow(label: "5h", shape: .rollingWindow(used: 40, limit: 100, windowStart: Date(), resetAt: Date()))],
            usageDetail: nil
        )
        try storage.save(persisted)
        let scheduler = Scheduler(
            registry: registry,
            storage: storage,
            alertEngine: AlertEngine(),
            alertDispatcher: AlertDispatcher(sender: FakeNotificationSender())
        )
        let model = AppModel(registry: registry, scheduler: scheduler, storage: storage)

        await model.refreshNow()

        XCTAssertNotNil(model.errorsByProvider["claude"])
        XCTAssertEqual(model.snapshotsByProvider["claude"], persisted)
    }

    func test_recomputeForecastsPublishesForecastFromPersisted24HourHistory() async throws {
        let now = Date()
        let provider = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        let registry = PluginRegistry()
        registry.register(provider)
        let storage = FakeStorage()
        for snapshot in renewableForecastSnapshots(now: now) {
            try storage.save(snapshot)
        }
        let model = AppModel(
            registry: registry,
            scheduler: forecastScheduler(registry: registry, storage: storage),
            storage: storage,
            defaults: freshDefaults(#function)
        )
        let id = ForecastWindowID(providerId: "claude", windowLabel: "weekly")

        await model.recomputeForecasts(providerId: "claude", now: now)

        let forecast = try XCTUnwrap(model.forecastsByWindow[id])
        XCTAssertEqual(forecast.state, .slowDown)
        XCTAssertEqual(forecast.samples.count, 6)
        XCTAssertEqual(forecast.currentUsedPercent, 40, accuracy: 0.0001)
        XCTAssertEqual(model.lanes(now: now).first?.runsOut, true)
    }

    func test_recomputeForecastsIncludesCapturedSnapshotOnceWhenHistoryLagsWrite() async throws {
        let now = Date()
        let snapshots = renewableForecastSnapshots(now: now)
        let current = try XCTUnwrap(snapshots.last)
        let provider = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        let registry = PluginRegistry()
        registry.register(provider)
        let storage = ForecastHistoryLagStorage(
            latest: current,
            historicalSnapshots: Array(snapshots.dropLast())
        )
        let model = AppModel(
            registry: registry,
            scheduler: forecastScheduler(registry: registry, storage: storage),
            storage: storage,
            defaults: freshDefaults(#function)
        )
        let id = ForecastWindowID(providerId: "claude", windowLabel: "weekly")

        let result = await waitForForecast(id, in: model)
        let forecast = try XCTUnwrap(result)

        XCTAssertEqual(forecast.state, .slowDown)
        XCTAssertEqual(forecast.samples.map(\.usedPercent), [10, 15, 20, 25, 30, 40])
        XCTAssertEqual(forecast.samples.filter { $0.date == current.fetchedAt }.count, 1)
    }

    func test_initRecomputesForecastsFromPersistedSeedInBackground() async throws {
        let now = Date()
        let provider = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        let registry = PluginRegistry()
        registry.register(provider)
        let storage = FakeStorage()
        for snapshot in renewableForecastSnapshots(now: now) {
            try storage.save(snapshot)
        }
        let model = AppModel(
            registry: registry,
            scheduler: forecastScheduler(registry: registry, storage: storage),
            storage: storage,
            defaults: freshDefaults(#function)
        )
        let id = ForecastWindowID(providerId: "claude", windowLabel: "weekly")

        let forecast = await waitForForecast(id, in: model)

        XCTAssertEqual(forecast?.state, .slowDown)
    }

    func test_successfulFetchRecomputesForecastsFromPersistedHistory() async throws {
        let now = Date()
        let snapshots = renewableForecastSnapshots(now: now)
        let provider = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        provider.snapshotToReturn = snapshots.last
        let registry = PluginRegistry()
        registry.register(provider)
        let storage = FakeStorage()
        for snapshot in snapshots.dropLast() {
            try storage.save(snapshot)
        }
        let model = AppModel(
            registry: registry,
            scheduler: forecastScheduler(registry: registry, storage: storage),
            storage: storage,
            defaults: freshDefaults(#function)
        )
        let id = ForecastWindowID(providerId: "claude", windowLabel: "weekly")

        await model.refreshNow()
        let forecast = await waitForForecast(id, in: model) {
            $0.currentUsedPercent == 40 && $0.samples.count == 6
        }

        XCTAssertEqual(forecast?.state, .slowDown)
    }

    func test_recomputeForecastsStorageFailurePreservesPublishedForecastAndProviderState() async throws {
        let now = Date()
        let provider = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        let registry = PluginRegistry()
        registry.register(provider)
        let storage = ForecastReadFailingStorage()
        for snapshot in renewableForecastSnapshots(now: now) {
            try storage.save(snapshot)
        }
        let model = AppModel(
            registry: registry,
            scheduler: forecastScheduler(registry: registry, storage: storage),
            storage: storage,
            defaults: freshDefaults(#function)
        )

        let id = ForecastWindowID(providerId: "claude", windowLabel: "weekly")
        _ = await waitForForecast(id, in: model)
        let published = model.forecastsByWindow
        XCTAssertFalse(published.isEmpty)

        storage.shouldFailSnapshotsRead = true
        await model.recomputeForecasts(providerId: "claude", now: now)

        XCTAssertEqual(model.forecastsByWindow, published)
        XCTAssertNil(model.errorsByProvider["claude"])
        XCTAssertNil(model.errorKindByProvider["claude"])
    }

    // MARK: - Provider order

    private func isolatedProviderOrderDefaults() -> UserDefaults {
        let defaults = UserDefaults.forTest()
        return defaults
    }

    private func providerOrderScheduler(registry: PluginRegistry) -> Scheduler {
        Scheduler(
            registry: registry,
            storage: FakeStorage(),
            alertEngine: AlertEngine(),
            alertDispatcher: AlertDispatcher(sender: FakeNotificationSender())
        )
    }

    func test_orderedProviders_withoutSavedOrder_followsPreferencesDefaultNotRegistry() {
        let registry = PluginRegistry()
        for id in ["openrouter", "claude", "mimo"] {
            registry.register(FakeUsageProvider(id: id, displayName: id))
        }
        let defaults = isolatedProviderOrderDefaults()
        let model = AppModel(
            registry: registry,
            scheduler: providerOrderScheduler(registry: registry),
            defaults: defaults
        )
        XCTAssertEqual(model.orderedProviders.map(\.id), ["claude", "openrouter", "mimo"])
    }

    // MARK: - Popover hidden providers

    /// A escolha sobrevive a um relançamento, igual aos pinos e à ordem das contas.
    func test_popoverHiddenProviders_persist_roundTrip() {
        let registry = PluginRegistry()
        registry.register(FakeUsageProvider(id: "claude", displayName: "Claude"))
        registry.register(FakeUsageProvider(id: "mimo", displayName: "MiMo"))
        let defaults = isolatedProviderOrderDefaults()
        let scheduler = providerOrderScheduler(registry: registry)
        let model = AppModel(registry: registry, scheduler: scheduler, defaults: defaults)

        model.popoverHiddenProviders = ["mimo"]

        let reloaded = AppModel(registry: registry, scheduler: scheduler, defaults: defaults)
        XCTAssertEqual(reloaded.popoverHiddenProviders, ["mimo"])
        XCTAssertTrue(reloaded.isShown("claude"))
        XCTAssertFalse(reloaded.isShown("mimo"))
    }
    // MARK: - Contas

    func test_verifiedSnapshotAppearsImmediatelyAndRemovedAccountCannotReturn() throws {
        let storage = FakeStorage()
        let account = AccountInstance(id: "deepseek#abc123", kind: .deepseek)
        let model = makeAccountsModel(extra: [account], storage: storage)
        let snapshot = ProviderSnapshot(providerId: account.id, fetchedAt: Date(),
                                        quotas: [QuotaWindow(label: "balance", shape: .creditBalance(remaining: 10, currency: "USD"))],
                                        usageDetail: nil)
        model.recordValidatedSnapshot(snapshot)
        XCTAssertEqual(model.snapshotsByProvider[account.id], snapshot)
        XCTAssertEqual(try storage.latestSnapshot(providerId: account.id), snapshot)
        try model.removeAccount(id: account.id)
        model.recordValidatedSnapshot(snapshot)
        XCTAssertNil(model.snapshotsByProvider[account.id])
        XCTAssertNil(try storage.latestSnapshot(providerId: account.id))
    }

    /// Registry montado como o app monta (uma conta legada por tipo), com provedores
    /// falsos rotulados pela mesma regra do `ProviderFactory`.
    private func makeAccountsModel(
        extra: [AccountInstance] = [],
        storage: FakeStorage = FakeStorage(),
        tokens: InMemoryTokenStore = InMemoryTokenStore()
    ) -> AppModel {
        let defaults = isolatedProviderOrderDefaults()
        let preferences = PreferencesStore(store: defaults, secretStore: FakeSecretStore())
        preferences.accounts = AccountsCatalog.defaultAccounts + extra
        let registry = PluginRegistry()
        let baseNames: [AccountKind: String] = [.claude: "Claude Code", .codex: "Codex", .cursor: "Cursor", .grokbot: "GrokBot"]
        let factory: (AccountInstance) -> [UsageProvider] = { account in
            var ids = [account.id]
            if account.kind == .cursor { ids.append(AccountID.grokBotId(forCursor: account.id)) }
            return ids.map { id in
                let fake = FakeUsageProvider(id: id, displayName: baseNames[AccountID.kind(of: id)!] ?? id)
                fake.isAuthenticatedResult = false
                return ProviderFactory.labeled(fake, account: account, all: [account], preferences: preferences)
            }
        }
        for account in preferences.accounts { factory(account).forEach(registry.register) }
        let model = AppModel(registry: registry, scheduler: providerOrderScheduler(registry: registry),
                             storage: storage, defaults: defaults, preferences: preferences)
        model.providerFactory = factory
        model.credentialEraser = { try tokens.delete(providerId: $0.id) }
        return model
    }

    func test_addAccount_registersInsertsAfterSiblingsAndStartsLoop() {
        let model = makeAccountsModel()
        model.commitAccount(AccountInstance(id: "claude#abc123", kind: .claude))
        XCTAssertEqual(Array(model.orderedProviders.map(\.id).prefix(2)), ["claude", "claude#abc123"])
        XCTAssertTrue(model.accounts.contains { $0.id == "claude#abc123" })
        XCTAssertTrue(model.isLooping(providerId: "claude#abc123"))
    }

    func test_addAccount_persistsAcrossRelaunch() {
        let model = makeAccountsModel()
        model.commitAccount(AccountInstance(id: "codex#abc123", kind: .codex))
        XCTAssertEqual(model.persistedAccounts.last?.id, "codex#abc123")
    }

    func test_addCursorAccount_alsoRegistersGrokBotTwin() {
        let model = makeAccountsModel()
        model.commitAccount(AccountInstance(id: "cursor#abc123", kind: .cursor))
        let ids = model.orderedProviders.map(\.id)
        XCTAssertTrue(ids.contains("cursor#abc123"))
        XCTAssertTrue(ids.contains("cursor-grokbot#abc123"))
    }

    func test_removeAccount_forgetsSnapshotsErrorsPinsAndCredential() throws {
        let extra = AccountInstance(id: "claude#abc123", kind: .claude)
        let storage = FakeStorage()
        try storage.save(ProviderSnapshot(providerId: "claude#abc123", fetchedAt: Date(), quotas: [
            QuotaWindow(label: "5h", shape: .rollingWindow(used: 10, limit: 100, windowStart: Date(), resetAt: Date().addingTimeInterval(3600)))
        ], usageDetail: nil))
        let tokens = InMemoryTokenStore()
        try tokens.save(OAuthToken(accessToken: "t", refreshToken: nil, expiresAt: nil, extra: [:]), providerId: "claude#abc123")
        let model = makeAccountsModel(extra: [extra], storage: storage, tokens: tokens)
        XCTAssertNotNil(model.snapshotsByProvider["claude#abc123"])
        model.display.bar.picks = ["claude#abc123"]
        model.display.paints["claude#abc123"] = .swatch(.pink)
        model.popoverHiddenProviders = ["claude#abc123"]

        try model.removeAccount(id: "claude#abc123")

        XCTAssertNil(model.snapshotsByProvider["claude#abc123"])
        XCTAssertEqual(model.display.bar.picks, [])
        XCTAssertEqual(model.display.paints, [:])
        XCTAssertFalse(model.popoverHiddenProviders.contains("claude#abc123"))
        XCTAssertNil(tokens.load(providerId: "claude#abc123"))
        XCTAssertTrue(try storage.snapshots(providerId: "claude#abc123", since: .distantPast).isEmpty)
        XCTAssertFalse(model.orderedProviders.contains { $0.id == "claude#abc123" })
        XCTAssertFalse(model.accounts.contains { $0.id == "claude#abc123" })
        XCTAssertFalse(model.isLooping(providerId: "claude#abc123"))
    }

    /// Revisão: o id legado é reaproveitado ao re-adicionar — não pode herdar a região
    /// nem a identidade da conta removida.
    func test_removeAccount_resetsPerAccountPreferencesAndIdentityAttempt() async throws {
        let model = makeAccountsModel()
        model.preferencesForTesting.setMinimaxRegionRaw("china", instanceId: "minimax")
        model.preferencesForTesting.setRefreshInterval(120, for: "minimax")
        var resolved = 0
        model.identityResolver = { _ in resolved += 1; return AccountIdentity() }
        model.markIdentityAttemptedForTesting("minimax")

        try model.removeAccount(id: "minimax")

        XCTAssertEqual(model.preferencesForTesting.minimaxRegionRaw(instanceId: "minimax"), "global")
        XCTAssertEqual(model.preferencesForTesting.refreshInterval(for: "minimax", default: 300), 300)
        XCTAssertFalse(model.identityWasAttemptedForTesting("minimax"))
    }

    func test_removeCursorAccount_cascadesToGrokBotTwin() throws {
        let model = makeAccountsModel(extra: [AccountInstance(id: "cursor#abc123", kind: .cursor)])
        try model.removeAccount(id: "cursor#abc123")
        XCTAssertFalse(model.orderedProviders.contains { $0.id == "cursor-grokbot#abc123" })
    }

    /// O login do Cursor é do Cursor: a conta sai daqui, com o GrokBot dela, e não volta sozinha.
    func test_removeAccount_ofAnAppOnThisMac_staysOut() throws {
        let model = makeAccountsModel()
        XCTAssertThrowsError(try model.removeAccount(id: "cursor-grokbot"), "sai junto com o Cursor")
        for id in ["cursor", "mimo"] { try model.removeAccount(id: id) }
        XCTAssertFalse(model.orderedProviders.contains { ["cursor", "cursor-grokbot", "mimo"].contains($0.id) })
        XCTAssertEqual(model.preferencesForTesting.removedAccounts, ["cursor", "mimo"])
        XCTAssertFalse(model.persistedAccounts.contains { ["cursor", "mimo"].contains($0.id) })

        model.commitAccount(AccountInstance(id: "mimo", kind: .mimo))
        XCTAssertEqual(model.preferencesForTesting.removedAccounts, ["cursor"], "quem volta deixa de estar removido")
        XCTAssertTrue(model.persistedAccounts.contains { $0.id == "mimo" })
    }

    func test_removeLegacyOAuthAccount_isAllowed() throws {
        let model = makeAccountsModel()
        try model.removeAccount(id: "claude")
        XCTAssertFalse(model.accounts.contains { $0.id == "claude" })
    }

    func test_renameAccount_updatesDisplayName() {
        let model = makeAccountsModel()
        model.renameAccount(id: "claude", nickname: "Trabalho")
        XCTAssertEqual(model.orderedProviders.first { $0.id == "claude" }?.displayName, "Claude Code · Trabalho")
        model.renameAccount(id: "claude", nickname: "  ")
        XCTAssertEqual(model.orderedProviders.first { $0.id == "claude" }?.displayName, "Claude Code")
    }

    func test_setIdentity_storesEmailAndKey() {
        let model = makeAccountsModel()
        model.setIdentity(id: "codex", email: "c@x.com", identityKey: "c@x.com")
        XCTAssertEqual(model.accounts.first { $0.id == "codex" }?.email, "c@x.com")
        XCTAssertEqual(model.persistedAccounts.first { $0.id == "codex" }?.identityKey, "c@x.com")
    }

    func test_successfulFetch_backfillsMissingEmailOncePerLaunch() async {
        let codex = FakeUsageProvider(id: "codex", displayName: "Codex")
        codex.snapshotToReturn = ProviderSnapshot(providerId: "codex", fetchedAt: Date(), quotas: [], usageDetail: nil)
        let registry = PluginRegistry(); registry.register(codex)
        let defaults = isolatedProviderOrderDefaults()
        let preferences = PreferencesStore(store: defaults, secretStore: FakeSecretStore())
        let model = AppModel(registry: registry, scheduler: providerOrderScheduler(registry: registry),
                             defaults: defaults, preferences: preferences)
        var calls = 0
        model.identityResolver = { _ in
            calls += 1
            return AccountIdentity(email: "c@x.com", identityKey: "c@x.com")
        }

        await model.refreshNow()
        for _ in 0..<200 where model.accounts.first(where: { $0.id == "codex" })?.email == nil { await Task.yield() }
        await model.refreshNow()
        for _ in 0..<50 { await Task.yield() }

        XCTAssertEqual(model.accounts.first { $0.id == "codex" }?.email, "c@x.com")
        XCTAssertEqual(preferences.accounts.first { $0.id == "codex" }?.identityKey, "c@x.com")
        XCTAssertEqual(calls, 1)
    }

    func test_concurrentAnalyticsLoads_shareTheSameInFlightScan() async {
        actor CallCounter {
            private(set) var value = 0
            func increment() { value += 1 }
        }

        let model = makeAccountsModel()
        let counter = CallCounter()
        model.analyticsLoaders["claude"] = {
            await counter.increment()
            try? await Task.sleep(nanoseconds: 100_000_000)
            return TokenAnalytics(dailyBuckets: [DailyTokens(day: TokenAnalytics.dayKey(Date()), tokens: 10)])
        }

        async let first = model.loadAnalyticsIfStale(providerId: "claude", maxAge: 0)
        async let second = model.loadAnalyticsIfStale(providerId: "claude", maxAge: 0)
        _ = await (first, second)

        let calls = await counter.value
        XCTAssertEqual(calls, 1)
    }

    func test_analyticsLoadWithoutData_marksUnavailableAndDoesNotRestartImmediately() async {
        actor CallCounter {
            private(set) var value = 0
            func increment() { value += 1 }
        }

        let model = makeAccountsModel()
        let counter = CallCounter()
        model.analyticsLoaders["claude"] = {
            await counter.increment()
            return nil
        }

        await model.loadAnalyticsIfStale(providerId: "claude", maxAge: 300)
        await model.loadAnalyticsIfStale(providerId: "claude", maxAge: 300)

        let calls = await counter.value
        XCTAssertEqual(calls, 1)
        XCTAssertTrue(model.analyticsUnavailableProviderIds.contains("claude"))
        XCTAssertFalse(model.analyticsLoadingProviderIds.contains("claude"))
        XCTAssertNil(model.analyticsByProvider["claude"])
    }

    /// Codex tem analytics pela API da conta, então cada conta Codex ganha o seu. Claude e
    /// OpenCode leem disco local, que é da máquina inteira: só a conta legada tem.
    func test_analyticsLoaders_followCodexInstances() throws {
        let model = makeAccountsModel()
        let noAnalytics: () async -> TokenAnalytics? = { nil }
        model.analyticsLoaderFactory = { (account: AccountInstance) -> (() async -> TokenAnalytics?)? in
            if account.kind == .codex { return noAnalytics }
            if account.kind == .claude && AccountID.isLegacy(account.id) { return noAnalytics }
            return nil
        }
        model.commitAccount(AccountInstance(id: "codex#abc123", kind: .codex))
        model.commitAccount(AccountInstance(id: "claude#abc123", kind: .claude))
        XCTAssertTrue(model.analyticsProviderIds.contains("codex#abc123"))
        XCTAssertFalse(model.analyticsProviderIds.contains("claude#abc123"))

        try model.removeAccount(id: "codex#abc123")
        XCTAssertFalse(model.analyticsProviderIds.contains("codex#abc123"))
        XCTAssertNil(model.analyticsLoaders["codex#abc123"])
    }

    /// Sem contas extras, nada muda: mesmos ids, mesma ordem, mesmos nomes.
    func test_legacyOnlyModel_keepsTodaysIdsAndNames() {
        let model = makeAccountsModel()
        XCTAssertEqual(model.accounts, AccountsCatalog.defaultAccounts)
        XCTAssertEqual(model.orderedProviders.first { $0.id == "claude" }?.displayName, "Claude Code")
    }
}

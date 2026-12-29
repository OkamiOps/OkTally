// Sources/OkTally/App/AppModel.swift
import Combine
import Foundation
import os

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshotsByProvider: [String: ProviderSnapshot] = [:]
    @Published private(set) var errorsByProvider: [String: String] = [:]
    /// Kept alongside `errorsByProvider`'s `String` messages (unchanged, still what the
    /// menu bar/cards display as text) so callers can also classify the failure — e.g.
    /// `ProviderCardView` uses this to avoid painting "not configured yet" the same red
    /// as a real fetch failure.
    @Published private(set) var errorKindByProvider: [String: ProviderErrorPresentation] = [:]

    /// Previsões por janela renovável, calculadas a partir dos snapshots persistidos das
    /// últimas 24h. Uma falha de leitura nunca limpa o último resultado publicado.
    @Published private(set) var forecastsByWindow: [ForecastWindowID: UsageForecast] = [:]

    /// O caminho de cada cota nos últimos dias, para o começo dos gráficos. Só os pontos em que
    /// ela mudou.
    @Published var trails: [ForecastWindowID: [UsageHistoryPoint]] = [:]

    /// Custo estimado (USD) por provider, calculado quando um snapshot traz `usageDetail`
    /// e o `PricingEngine` conhece os modelos. Ausente = sem dados para precificar.
    @Published private(set) var estimatedCostByProvider: [String: Decimal] = [:]

    /// As atualizações do próprio app (injetado pelo app). `nil` num build que não se
    /// atualiza: testes, `swift run` e o `.app` que sai do `build_app.sh`.
    var updates: UpdateController?
    /// Abrir junto com o Mac. `nil` quando o app roda de um lugar que não vai existir no
    /// próximo login (ver `SystemLoginItem.canStay`).
    var loginItem: LoginItemController?
    var kiroSwitch: KiroSwitch?
    /// As cotas para os agentes deste Mac. `nil` quando o comando não vem com o app.
    var agentSkill: AgentSkill?
    /// Avisa que uma cota vai acabar antes de renovar (injetado pelo app).
    var forecastAlerter: ForecastAlerter?
    /// Avisa que uma cota voltou, que vai sobrar, ou que um login caiu (injetado pelo app).
    var accountWatch: AccountWatch?
    /// Onde agentes e scripts leem as cotas. `nil` = não grava.
    var quotaReportFile: URL?
    var quotaReportTask: Task<Void, Never>?
    var currentVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    /// Estatísticas de uso em tokens por provider (heatmap/streaks), carregadas sob
    /// demanda quando as páginas de análise abrem. Fontes registradas em
    /// `analyticsLoaders` pelo app (Codex/Cursor via API; Claude/OpenCode/Devin lendo artefatos locais).
    @Published private(set) var analyticsByProvider: [String: TokenAnalytics] = [:]
    /// Estados separados porque `nil` sozinho é ambíguo: pode significar "ainda não
    /// carregou", "está carregando" ou "a fonte existe, mas não retornou contadores".
    /// Sem essa distinção a página de detalhe ficava com spinner eterno num provider
    /// simplesmente sem dados utilizáveis.
    @Published private(set) var analyticsLoadingProviderIds: Set<String> = []
    @Published private(set) var analyticsUnavailableProviderIds: Set<String> = []
    private var analyticsLoadedAt: [String: Date] = [:]
    /// Scan em voo por provider. A aba agregada e a página de detalhe podem abrir ao
    /// mesmo tempo; sem este dedupe, duas varreduras do corpus de vários GB do Claude
    /// corriam em paralelo e pareciam um app travado.
    private var analyticsTasks: [String: Task<TokenAnalytics?, Never>] = [:]
    var analyticsLoaders: [String: () async -> TokenAnalytics?] = [:]
    /// Fonte de analytics de uma conta nova (ou `nil` quando o tipo não tem, ou quando a
    /// fonte é local e já pertence à conta legada). Injetado pelo app.
    var analyticsLoaderFactory: ((AccountInstance) -> (() async -> TokenAnalytics?)?)?

    /// Providers com fonte de analytics, na ordem visível das contas (para a aba "Análise").
    var analyticsProviderIds: [String] {
        orderedProviders.map(\.id).filter { analyticsLoaders[$0] != nil }
    }

    /// Melhor custo disponível para uma conta. O custo do analytics é preferido porque
    /// carrega origem/período (ex.: custo medido do OpenCode ou ciclo do Cursor); a
    /// estimativa antiga por `usageDetail` fica como fallback para fontes ainda sem
    /// analytics carregado. Assim uma conta nunca é somada duas vezes pelos dois caminhos.
    func costSummary(for providerId: String) -> AnalyticsCostSummary? {
        if let cost = analyticsByProvider[providerId]?.cost { return cost }
        guard let amount = estimatedCostByProvider[providerId] else { return nil }
        return AnalyticsCostSummary(amountUSD: amount, kind: .apiEquivalent, period: .last30Days)
    }

    func loadAnalyticsIfStale(providerId: String, maxAge: TimeInterval = 300) async {
        if let loadedAt = analyticsLoadedAt[providerId], Date().timeIntervalSince(loadedAt) < maxAge { return }

        let task: Task<TokenAnalytics?, Never>
        if let inFlight = analyticsTasks[providerId] {
            task = inFlight
        } else {
            guard let loader = analyticsLoaders[providerId] else { return }
            // Detached de propósito: scanners locais não podem herdar o MainActor só
            // porque a chamada nasceu nele. O estado volta a ser publicado aqui, no actor.
            let newTask = Task.detached(priority: .utility) { await loader() }
            analyticsTasks[providerId] = newTask
            analyticsLoadingProviderIds.insert(providerId)
            analyticsUnavailableProviderIds.remove(providerId)
            task = newTask
        }

        let reading = await task.value
        if analyticsTasks[providerId] == task {
            analyticsTasks[providerId] = nil
        }
        analyticsLoadingProviderIds.remove(providerId)
        // A conta pode ter saído durante a leitura: gravar agora ressuscitaria o histórico
        // que o `removeAccount` acabou de apagar.
        guard analyticsLoaders[providerId] != nil else { return }
        if let analytics = withHistory(reading, providerId: providerId) {
            analyticsByProvider[providerId] = analytics
            analyticsUnavailableProviderIds.remove(providerId)
        } else if analyticsByProvider[providerId] == nil {
            analyticsUnavailableProviderIds.insert(providerId)
        }
        // Também marcamos tentativa sem dados: scanners locais são pesados demais para
        // recomeçar a cada abertura de tela só porque o corpus está ausente/vazio. Uma
        // falha transitória ainda é repetida depois de `maxAge`.
        analyticsLoadedAt[providerId] = Date()
    }

    /// A leitura de agora mais os dias que a fonte já esqueceu. Se o histórico falhar, a
    /// leitura vale sozinha.
    private func withHistory(_ reading: TokenAnalytics?, providerId: String) -> TokenAnalytics? {
        guard let tokenHistory else { return reading }
        do {
            let days = try tokenHistory.merge(reading?.dailyBuckets ?? [], providerId: providerId)
            return days.isEmpty ? reading : (reading ?? TokenAnalytics(dailyBuckets: [])).withDays(days)
        } catch {
            Self.log.error("Falha ao guardar os tokens de \(providerId, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return reading
        }
    }

    func loadAllAnalyticsIfStale(maxAge: TimeInterval = 300) async {
        let providerIds = analyticsProviderIds
        guard !providerIds.isEmpty else { return }

        // Cada provider continua em paralelo, mas através do caminho deduplicado acima:
        // abrir a Análise enquanto o detalhe do Claude já está carregando reutiliza a
        // mesma task em vez de iniciar uma segunda varredura do mesmo corpus.
        await withTaskGroup(of: Void.self) { group in
            for providerId in providerIds {
                group.addTask { await self.loadAnalyticsIfStale(providerId: providerId, maxAge: maxAge) }
            }
        }
    }

    /// Ordem das contas no app inteiro. Vazio = nunca arrastou, e `orderedProviders` cai na lista de
    /// sempre.
    @Published var providerOrder: [String] {
        didSet { preferences.providerOrder = providerOrder }
    }

    @Published var accountSort: AccountSort { didSet { preferences.accountSort = accountSort } }
    /// A ordem de antes da última mudança, por alguns segundos.
    @Published var orderToRestore: (order: [String], sort: AccountSort)?
    var forgetOrderTask: Task<Void, Never>?

    /// A conta aberta no menu. Clicar numa linha da ilha abre o menu nela.
    @Published var menuSelection: String?
    /// O aviso que a ilha está mostrando agora.
    @Published private(set) var islandNews: IslandNews?
    private var newsTask: Task<Void, Never>?

    /// A ilha mostra o aviso por alguns segundos e volta ao que era.
    /// - Parameter isSample: pedido em Ajustes, vale mesmo com os avisos da ilha desligados.
    func tellOnIsland(_ news: IslandNews, isSample: Bool = false) {
        guard isSample || (display.showsIsland && display.islandTellsNews) else { return }
        islandNews = news
        newsTask?.cancel()
        newsTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4.2))
            guard !Task.isCancelled else { return }
            self?.islandNews = nil
        }
    }

    /// Tema, cores, ilha e barra.
    let display: Display
    let alerts: AlertSettings
    private var observers: [AnyCancellable] = []

    /// Instalação nova: o menu mostra primeiro o que achou neste Mac.
    @Published var isWelcoming: Bool { didSet { preferences.isWelcoming = isWelcoming } }

    /// Contas fora do menu, da ilha aberta e do Horizonte. Continuam acompanhadas e avisando.
    @Published var popoverHiddenProviders: Set<String> {
        didSet { preferences.popoverHiddenProviders = popoverHiddenProviders }
    }

    /// A escala de cor por quanto resta, usada quando a cor das barras mostra isso.
    @Published var usageColorScale: UsageColorScale {
        didSet { preferences.usageColorScale = usageColorScale }
    }

    /// O idioma escolhido, `nil` = o do sistema. Trocar refaz as telas na hora
    /// (`inAppLanguage`), e por isso quem escreve em `AppLanguage.current` é só daqui.
    @Published var language: AppLanguage? {
        didSet {
            preferences.language = language
            AppLanguage.current = language ?? .automatic()
            errorsByProvider = lastErrors.mapValues(\.localizedDescription)
        }
    }
    /// Os erros por trás de `errorsByProvider`, para o texto poder ser refeito.
    private var lastErrors: [String: Error] = [:]

    // MARK: - Contas

    /// As contas acompanhadas. Espelho publicado de `PreferencesStore.accounts` — a
    /// escrita passa sempre por aqui para disco e tela ficarem juntos.
    @Published private(set) var accounts: [AccountInstance]

    /// Monta os provedores de uma conta nova (injetado pelo app com o `ProviderFactory`).
    var providerFactory: ((AccountInstance) -> [UsageProvider])?
    /// Apaga a credencial de uma conta removida (Keychain OAuth ou chave de API).
    var credentialEraser: ((AccountInstance) throws -> Void)?

    /// Descobre e-mail/identidade de uma conta (injetado pelo app com o
    /// `AccountEmailResolver`).
    var identityResolver: ((AccountInstance) async -> AccountIdentity)?
    /// Contas cuja identidade já foi procurada neste launch — uma tentativa só, para não
    /// somar chamadas ao perfil a cada poll quando a fonte não tem e-mail.
    private var identityAttempted: Set<String> = []

    /// Id do rascunho de conta em andamento (menu "+"), ou `nil`. Vive no modelo — e não
    /// na view — para as guardas de credencial serem testáveis: só uma conta existente
    /// ou o rascunho ATIVO podem ter credencial gravada.
    private(set) var activeDraftGeneration = UUID()
    var activeDraftId: String? {
        didSet { activeDraftGeneration = UUID() }
    }

    // Ganchos de teste (internos; o app não usa).
    var preferencesForTesting: PreferencesStore { preferences }
    func markIdentityAttemptedForTesting(_ id: String) { identityAttempted.insert(id) }
    func identityWasAttemptedForTesting(_ id: String) -> Bool { identityAttempted.contains(id) }

    /// O que está gravado — usado em testes para provar a persistência.
    var persistedAccounts: [AccountInstance] { preferences.accounts }

    private static let log = Logger(subsystem: "com.oktally.app", category: "accounts")
    private let registry: PluginRegistry
    private let scheduler: Scheduler
    private let storage: StorageManaging?
    private let tokenHistory: TokenHistoryStoring?
    private let pricingEngine: PricingEngine?
    private let preferences: PreferencesStore

    init(
        registry: PluginRegistry,
        scheduler: Scheduler,
        storage: StorageManaging? = nil,
        tokenHistory: TokenHistoryStoring? = nil,
        pricingEngine: PricingEngine? = nil,
        defaults: UserDefaults = .standard,
        preferences: PreferencesStore? = nil
    ) {
        self.registry = registry
        self.scheduler = scheduler
        self.storage = storage
        self.tokenHistory = tokenHistory
        self.pricingEngine = pricingEngine
        // Sobre os MESMOS `defaults` do modelo: um store construído à parte apontaria
        // para `UserDefaults.standard` e um teste com suite própria vazaria para a
        // preferência real do dono.
        let preferences = preferences ?? PreferencesStore(store: defaults)
        self.preferences = preferences
        self.providerOrder = preferences.providerOrder
        self.popoverHiddenProviders = preferences.popoverHiddenProviders
        self.accountSort = preferences.accountSort
        self.isWelcoming = preferences.isWelcoming
        self.display = Display(preferences: preferences)
        self.alerts = AlertSettings(preferences: preferences)
        self.accounts = preferences.accounts
        self.usageColorScale = preferences.usageColorScale
        self.language = preferences.language
        // Seed from the last persisted snapshot per provider so a relaunch (or a provider
        // whose next fetch fails) shows the last known usage instead of nothing. Each
        // snapshot carries its own `fetchedAt`, so the UI can label it as stale.
        var seededForecastProviderIds: [String] = []
        if let storage {
            for provider in registry.providers {
                if let snapshot = try? storage.latestSnapshot(providerId: provider.id), !snapshot.quotas.isEmpty {
                    snapshotsByProvider[provider.id] = snapshot
                    seededForecastProviderIds.append(provider.id)
                }
            }
        }
        // Os dias guardados aparecem na hora. O custo, os modelos e o dia de hoje chegam com a
        // primeira leitura.
        if let tokenHistory {
            for provider in registry.providers {
                guard let days = try? tokenHistory.merge([], providerId: provider.id), !days.isEmpty else { continue }
                analyticsByProvider[provider.id] = TokenAnalytics(dailyBuckets: days)
            }
        }
        // O `didSet` não roda para atribuições feitas dentro do `init`.
        AppLanguage.current = language ?? .automatic()
        for providerId in seededForecastProviderIds {
            Task { [weak self] in
                await self?.recomputeForecasts(providerId: providerId)
            }
        }
        observers = [display.objectWillChange, alerts.objectWillChange].map { $0.sink { [weak self] in self?.objectWillChange.send() } }
        scheduler.onResult = { [weak self] result in
            Task { @MainActor in self?.apply(result) }
        }
        loadTrails(of: registry.providers.map(\.id), from: storage)
    }

    /// - Parameter collectTokensAfter: a primeira leitura dos tokens espera a abertura do
    ///   Mac passar; ela varre as conversas do Claude Code, que somam alguns gigabytes.
    func start(collectTokensAfter delay: Duration = .seconds(90)) {
        scheduler.startPeriodicLoop()
        tokenCollection = Task { [weak self] in
            try? await Task.sleep(for: delay)
            while !Task.isCancelled {
                await self?.loadAllAnalyticsIfStale(maxAge: 3600)
                try? await Task.sleep(for: Self.tokenCollectionInterval)
            }
        }
    }

    /// Antes os tokens só eram lidos quando alguém abria o menu, e um mês sem abrir bastava
    /// para a fonte apagar o que ninguém tinha visto.
    private var tokenCollection: Task<Void, Never>?
    private static let tokenCollectionInterval: Duration = .seconds(6 * 3600)

    func isLooping(providerId: String) -> Bool {
        scheduler.isLooping(id: providerId)
    }

    // MARK: - Ciclo de vida das contas

    /// Adiciona uma conta já logada: persiste, registra os provedores, liga o loop (com
    /// o atraso de irmãos) e a encaixa logo depois da última conta do mesmo tipo.
    func commitAccount(_ account: AccountInstance) {
        guard !accounts.contains(where: { $0.id == account.id }) else { return }
        var currentOrder = orderedProviders.map(\.id)
        accounts.append(account)
        preferences.removedAccounts.remove(account.id)
        preferences.accounts = accounts

        let providers = providerFactory?(account) ?? []
        registry.add(providers)
        if let loader = analyticsLoaderFactory?(account) {
            analyticsLoaders[account.id] = loader
        }
        let entries = registry.providers.map { ($0.id, $0.refreshInterval) }
        for provider in providers {
            scheduler.startLoop(for: provider, initialDelay: RefreshStagger.offset(of: provider.id, among: entries))
            let kind = AccountID.kind(of: provider.id)
            if let lastSibling = currentOrder.lastIndex(where: { AccountID.kind(of: $0) == kind }) {
                currentOrder.insert(provider.id, at: lastSibling + 1)
            } else {
                currentOrder.append(provider.id)
            }
        }
        providerOrder = currentOrder
    }

    /// Remove uma conta e tudo o que é dela: loop, provedores, credencial, histórico,
    /// ordem, aparência e estado publicado. O login de outro programa fica como está.
    func removeAccount(id: String) throws {
        guard AccountRemoval.canRemove(id) else { throw AccountError.cannotRemove(id) }
        guard let account = accounts.first(where: { $0.id == id }) else { throw AccountError.unknownAccount(id) }
        // A credencial primeiro: se o Keychain recusar, nada mudou e o dono pode tentar de novo.
        try credentialEraser?(account)

        let ids = AccountRemoval.cascadeIds(for: id)
        let removed = Set(ids)
        for providerId in ids {
            scheduler.stopLoop(id: providerId)
        }
        // Sai do registry ANTES de apagar o histórico: um fetch em voo confere o registry
        // antes de gravar, e assim não regrava o que vem a seguir.
        registry.remove(ids: removed)
        for providerId in ids {
            do {
                try storage?.deleteSnapshots(providerId: providerId)
                try tokenHistory?.delete(providerId: providerId)
            } catch {
                // A conta sai mesmo assim (credencial já foi apagada); o histórico órfão
                // não aparece em lugar nenhum. Fica registrado.
                Self.log.error("Falha ao apagar o histórico de \(providerId, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }

        if !removed.isDisjoint(with: providerOrder) { providerOrder.removeAll(where: removed.contains) }
        if !popoverHiddenProviders.isDisjoint(with: removed) { popoverHiddenProviders.subtract(removed) }

        for providerId in ids {
            snapshotsByProvider[providerId] = nil
            lastErrors[providerId] = nil
            errorsByProvider[providerId] = nil
            errorKindByProvider[providerId] = nil
            estimatedCostByProvider[providerId] = nil
            analyticsByProvider[providerId] = nil
            analyticsLoadedAt[providerId] = nil
            analyticsLoaders[providerId] = nil
        }
        forecastsByWindow = forecastsByWindow.filter { !removed.contains($0.key.providerId) }
        trails = trails.filter { !removed.contains($0.key.providerId) }
        display.forget(removed)
        alerts.forget(removed)
        accountWatch?.forget(removed)
        for providerId in ids {
            preferences.resetAccountPreferences(instanceId: providerId)
            identityAttempted.remove(providerId)
        }

        accounts.removeAll { $0.id == id }
        if AccountID.isLegacy(id) { preferences.removedAccounts.insert(id) }
        preferences.accounts = accounts
    }

    /// Apelido da conta. Vazio (ou só espaços) apaga o apelido.
    func renameAccount(id: String, nickname: String?) {
        let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines)
        updateAccount(id: id) { $0.nickname = (trimmed?.isEmpty ?? true) ? nil : trimmed }
    }

    /// A cota que fala pela conta em todo lugar. `nil` = automático.
    ///
    /// Recebe um `providerId`: o GrokBot pertence à conta do Cursor dele, e o diretório resolve isso.
    func setPrimaryWindow(providerId: String, windowLabel: String?) {
        guard let account = AccountDirectory(accounts: accounts).account(forProviderId: providerId)
        else { return }
        let trimmed = windowLabel?.trimmingCharacters(in: .whitespacesAndNewlines)
        updateAccount(id: account.id) {
            $0.primaryWindowLabel = (trimmed?.isEmpty ?? true) ? nil : trimmed
        }
    }

    /// E-mail e chave de dedup descobertos depois do login.
    func setIdentity(id: String, email: String?, identityKey: String?, autoLabel: String? = nil) {
        updateAccount(id: id) {
            $0.email = email
            $0.identityKey = identityKey
            if let autoLabel { $0.autoLabel = autoLabel }
        }
    }

    /// Backfill: contas sem e-mail (legadas de antes desta versão, ou cuja fonte falhou
    /// no login) ganham o e-mail na primeira leitura bem-sucedida do launch.
    private func resolveIdentityIfMissing(_ id: String) {
        guard let resolver = identityResolver,
              let account = accounts.first(where: { $0.id == id }),
              account.email == nil,
              account.identityKey == nil || AccountID.kind(of: id).map(Self.isAPIKeyKind) != true,
              identityAttempted.insert(id).inserted
        else { return }
        Task { [weak self] in
            let identity = await resolver(account)
            guard !identity.isEmpty else { return }
            await MainActor.run {
                guard let self, let current = self.accounts.first(where: { $0.id == id }) else { return }
                self.setIdentity(id: id, email: identity.email ?? current.email,
                                 identityKey: identity.identityKey ?? current.identityKey,
                                 autoLabel: identity.autoLabel)
            }
        }
    }

    /// Contas de chave nunca terão e-mail; uma vez com a impressão digital, não há mais
    /// o que procurar.
    private static func isAPIKeyKind(_ kind: AccountKind) -> Bool {
        kind.usesAPIKey
    }

    private func updateAccount(id: String, _ change: (inout AccountInstance) -> Void) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        var updated = accounts[index]
        change(&updated)
        guard updated != accounts[index] else { return }
        accounts[index] = updated
        preferences.accounts = accounts
        // Os rótulos são lidos das preferências pelos provedores; o `@Published` acima já
        // avisa as views, que releem `displayName`.
    }

    func refreshNow() async {
        _ = await scheduler.fetchAll()
    }

    /// Lê uma conta (e o GrokBot, se for a do Cursor dele) sem esperar a vez dela.
    func readNow(_ id: String) {
        for providerId in AccountRemoval.cascadeIds(for: id) { Task { await scheduler.fetch(id: providerId) } }
    }

    /// A successful read used to validate a new key is already a real snapshot.
    /// Publish it after enrollment instead of polling every provider again.
    func recordValidatedSnapshot(_ snapshot: ProviderSnapshot) {
        guard accounts.contains(where: { $0.id == snapshot.providerId }),
              registry.providers.contains(where: { $0.id == snapshot.providerId }) else { return }
        try? storage?.save(snapshot)
        apply(SchedulerFetchResult(providerId: snapshot.providerId, outcome: .success(snapshot)))
    }

    var orderedProviders: [UsageProvider] {
        let known = registry.providers
        let ids = ProviderOrder.resolved(saved: providerOrder, known: known.map(\.id))
        let byId = Dictionary(uniqueKeysWithValues: known.map { ($0.id, $0) })
        return ids.compactMap { byId[$0] }
    }

    /// Reads persisted history and performs the engine calculation off the MainActor.
    /// The captured snapshot is checked again before publication, so a slower older read
    /// cannot overwrite a newer provider fetch. Storage errors intentionally return
    /// without touching either forecasts or the provider's fetch-error presentation.
    func recomputeForecasts(providerId: String, now: Date = Date()) async {
        guard let storage, let capturedSnapshot = snapshotsByProvider[providerId] else { return }
        let since = now.addingTimeInterval(-24 * 3_600), month = now.addingTimeInterval(-31 * 24 * 3_600)

        let recomputed = await Task.detached(priority: .utility) { () -> [ForecastWindowID: UsageForecast]? in
            guard let persistedSnapshots = try? storage.snapshots(providerId: providerId, since: since) else {
                return nil
            }
            // `Scheduler` publishes the successful fetch before its following `save`.
            // If this detached read wins that race, the current sample still belongs to
            // the 24h series; append it once, while preserving the persisted path when
            // the save has already completed.
            let snapshots = persistedSnapshots.contains(capturedSnapshot)
                ? persistedSnapshots
                : persistedSnapshots + [capturedSnapshot]

            let history = ((try? storage.history(providerId: providerId, since: month, every: 3 * 3_600)) ?? []) + [capturedSnapshot]

            var forecasts: [ForecastWindowID: UsageForecast] = [:]
            for window in capturedSnapshot.quotas where UsageForecastEngine.isEligible(current: window, now: now) {
                let forecast = UsageForecastEngine.forecast(
                    providerId: providerId,
                    current: window,
                    snapshots: snapshots,
                    usualPerDay: UsagePace.usual(window, history: history, now: now),
                    now: now
                )
                forecasts[forecast.id] = forecast
            }
            return forecasts
        }.value

        guard let recomputed,
              snapshotsByProvider[providerId] == capturedSnapshot else {
            return
        }

        var merged = forecastsByWindow.filter { $0.key.providerId != providerId }
        merged.merge(recomputed) { _, newest in newest }
        forecastsByWindow = merged
        publishQuotaReport()
        guard registry.providers.contains(where: { $0.id == providerId }) else { return }
        await forecastAlerter?.consider(Array(recomputed.values), accountName: accountName(providerId), report: { quotaReport(now: now) }, now: now)
        if let accountWatch, let lane = lanes(now: now).first(where: { $0.id == providerId }) { await accountWatch.consider(lane, now: now) }
    }

    private func refreshEstimatedCost(for snapshot: ProviderSnapshot) {
        guard let pricingEngine, let details = snapshot.usageDetail, !details.isEmpty else { return }
        let providerId = snapshot.providerId
        Task { [weak self] in
            // Falha de rede na tabela de preços não é erro do provider — só deixa o
            // custo ausente até a próxima tentativa.
            try? await pricingEngine.refreshIfStale()
            let cost = await pricingEngine.estimatedCost(for: details)
            await MainActor.run { [weak self] in
                self?.estimatedCostByProvider[providerId] = cost
            }
        }
    }

    private func apply(_ result: SchedulerFetchResult) {
        // Um fetch que já estava em voo quando a conta foi removida não pode ressuscitá-la.
        guard registry.providers.contains(where: { $0.id == result.providerId }) else { return }
        switch result.outcome {
        case .success(let snapshot):
            let before = snapshotsByProvider[result.providerId]
            snapshotsByProvider[result.providerId] = snapshot
            if let accountWatch { Task { await accountWatch.saw(snapshot, before: before, name: accountName(result.providerId)) } }
            lastErrors[result.providerId] = nil
            errorsByProvider[result.providerId] = nil
            errorKindByProvider[result.providerId] = nil
            extendTrails(with: snapshot)
            Task { [weak self] in
                await self?.recomputeForecasts(providerId: result.providerId)
            }
            refreshEstimatedCost(for: snapshot)
            resolveIdentityIfMissing(result.providerId)
        case .failure(let error):
            lastErrors[result.providerId] = error
            errorsByProvider[result.providerId] = error.localizedDescription
            let kind = ProviderErrorPresentation.classify(error, lastGood: snapshotsByProvider[result.providerId]?.fetchedAt)
            errorKindByProvider[result.providerId] = kind
            if let accountWatch {
                let lastGood = snapshotsByProvider[result.providerId]?.fetchedAt
                Task { await accountWatch.failed(result.providerId, kind, name: accountName(result.providerId), lastGood: lastGood) }
            }
            publishQuotaReport()
        }
    }
}

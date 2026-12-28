// Sources/OkTally/App/AppModel.swift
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

    /// 24h de histórico por provider (worst-window used%), para o sparkline dos cards.
    /// Recomputado a partir do SQLite no seed inicial e após cada fetch bem-sucedido.
    @Published private(set) var historyByProvider: [String: [UsageHistoryPoint]] = [:]

    /// Previsões por janela renovável, calculadas a partir dos snapshots persistidos das
    /// últimas 24h. Uma falha de leitura nunca limpa o último resultado publicado.
    @Published private(set) var forecastsByWindow: [ForecastWindowID: UsageForecast] = [:]

    /// Custo estimado (USD) por provider, calculado quando um snapshot traz `usageDetail`
    /// e o `PricingEngine` conhece os modelos. Ausente = sem dados para precificar.
    @Published private(set) var estimatedCostByProvider: [String: Decimal] = [:]

    /// Deep-link das Preferências: setado pelos botões "Reconectar"/"Configurar" do
    /// popover imediatamente antes de abrir Ajustes; `PreferencesView` consome e zera.
    @Published var requestedPreferencesPane: String?

    /// As atualizações do próprio app (injetado pelo app). `nil` num build que não se
    /// atualiza: testes, `swift run` e o `.app` que sai do `build_app.sh`.
    var updates: UpdateController?
    /// Abrir junto com o Mac. `nil` quando o app roda de um lugar que não vai existir no
    /// próximo login (ver `SystemLoginItem.canStay`).
    var loginItem: LoginItemController?
    /// Avisa que uma cota vai acabar antes de renovar (injetado pelo app).
    var forecastAlerter: ForecastAlerter?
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

    var aggregatedAnalytics: TokenAnalytics? {
        TokenAnalytics.aggregate(analyticsProviderIds.compactMap { analyticsByProvider[$0] })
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

    /// Lê o histórico persistido da conta e deriva consumo de quota sem sair do MainActor
    /// por muito tempo: são poucos snapshots por provider, ao contrário do corpus do Claude.
    func quotaUsageStatistics(providerId: String, windowLabel: String, days: Int = 7) -> QuotaUsageStatistics? {
        guard let storage else { return nil }
        let since = Date().addingTimeInterval(-Double(days + 1) * 24 * 3600)
        guard let snapshots = try? storage.snapshots(providerId: providerId, since: since) else { return nil }
        return QuotaUsageStatistics.derive(snapshots: snapshots, windowLabel: windowLabel, days: days)
    }

    /// The quota windows shown in the menu bar, in the order they were pinned. Empty =
    /// automatic (worst window across all providers). Persisted across relaunches.
    @Published var menuBarPins: [MenuBarPin] {
        didSet {
            let joined = menuBarPins.map(\.stored).joined(separator: "\u{2}")
            if joined.isEmpty {
                defaults.removeObject(forKey: Self.menuBarPinsKey)
            } else {
                defaults.set(joined, forKey: Self.menuBarPinsKey)
            }
        }
    }
    /// Escolha de exibição de cada lugar: as duas asas do notch fechado e o número da
    /// barra de menu. `@Published` (e não lido do store a cada acesso) porque as views do
    /// notch observam este modelo — trocar o picker nas Preferências tem que repintar a
    /// asa na hora, sem reabrir nada. A gravação vai para o `PreferencesStore`, que é onde
    /// mora toda a preferência do app.
    @Published var notchLeadingSlot: QuotaSlot { didSet { preferences.notchLeadingSlot = notchLeadingSlot } }
    @Published var notchTrailingSlot: QuotaSlot { didSet { preferences.notchTrailingSlot = notchTrailingSlot } }
    @Published var notchBottomSlot: QuotaSlot { didSet { preferences.notchBottomSlot = notchBottomSlot } }
    @Published var menuBarSlot: QuotaSlot { didSet { preferences.menuBarSlot = menuBarSlot } }
    /// O card-herói do popover — quinto lugar escolhível, junto dos quatro acima. Mora
    /// aqui e não só no `PreferencesStore` pelo mesmo motivo dos outros quatro: o
    /// popover observa este modelo, e trocar o picker tem que repintar o card na hora.
    @Published var popoverHeroSlot: QuotaSlot { didSet { preferences.popoverHeroSlot = popoverHeroSlot } }

    /// Alvo do card de previsão. A escolha manual continua persistida mesmo quando a
    /// janela some temporariamente; `selectedForecast` então cai para automático.
    @Published var forecastSlot: ForecastSlot { didSet { preferences.forecastSlot = forecastSlot } }

    /// Ordem das contas na sidebar / popover / análise. Vazio = nunca arrastou,
    /// e `orderedProviders` cai na lista histórica das Preferências.
    @Published var providerOrder: [String] {
        didSet { preferences.providerOrder = providerOrder }
    }

    /// Contas escondidas do POPOVER — só ele. Pinos da barra de menu, notch e alertas
    /// continuam enxergando a conta normalmente; esconder é puramente "não quero ver
    /// isso na lista do menu", não "pare de acompanhar".
    @Published var popoverHiddenProviders: Set<String> {
        didSet { preferences.popoverHiddenProviders = popoverHiddenProviders }
    }

    /// A escala de cor do uso. `@Published` pelo mesmo motivo dos slots: editar as
    /// paradas em Preferências tem que repintar TODA a tela na hora, e as views observam
    /// este modelo.
    ///
    /// O `didSet` mantém três coisas em sincronia: o disco (`PreferencesStore`), o holder
    /// global que `QuotaPresentation` consulta (`UsageColorScaleHolder`, que é o único
    /// caminho possível para um enum estático chamado de dentro do `ImageRenderer` da
    /// barra de menu) e a própria publicação. A fonte de verdade é esta propriedade;
    /// ninguém mais escreve no holder.
    @Published var usageColorScale: UsageColorScale {
        didSet {
            preferences.usageColorScale = usageColorScale
            UsageColorScaleHolder.current = usageColorScale
        }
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
    @Published private(set) var accounts: [AccountInstance] {
        didSet { AccountDirectoryHolder.current = AccountDirectory(accounts: accounts) }
    }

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
    private static let menuBarPinsKey = "menuBarPins"
    private static let legacyMenuBarPinKey = "menuBarPin"
    private let defaults: UserDefaults

    struct MenuBarPin: Equatable {
        let providerId: String
        let windowLabel: String
        var stored: String { "\(providerId)\u{1}\(windowLabel)" }
        init(providerId: String, windowLabel: String) {
            self.providerId = providerId
            self.windowLabel = windowLabel
        }
        init?(stored: String?) {
            guard let parts = stored?.split(separator: "\u{1}", maxSplits: 1), parts.count == 2 else { return nil }
            self.providerId = String(parts[0])
            self.windowLabel = String(parts[1])
        }
    }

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
        self.defaults = defaults
        // Sobre os MESMOS `defaults` do modelo: um store construído à parte apontaria
        // para `UserDefaults.standard` e um teste com suite própria vazaria para a
        // preferência real do dono.
        let preferences = preferences ?? PreferencesStore(store: defaults)
        self.preferences = preferences
        self.notchLeadingSlot = preferences.notchLeadingSlot
        self.notchTrailingSlot = preferences.notchTrailingSlot
        self.notchBottomSlot = preferences.notchBottomSlot
        self.menuBarSlot = preferences.menuBarSlot
        self.popoverHeroSlot = preferences.popoverHeroSlot
        self.forecastSlot = preferences.forecastSlot
        self.providerOrder = preferences.providerOrder
        self.popoverHiddenProviders = preferences.popoverHiddenProviders
        self.accounts = preferences.accounts
        self.usageColorScale = preferences.usageColorScale
        self.language = preferences.language
        if let joined = defaults.string(forKey: Self.menuBarPinsKey) {
            self.menuBarPins = joined.split(separator: "\u{2}").compactMap { MenuBarPin(stored: String($0)) }
        } else if let legacy = MenuBarPin(stored: defaults.string(forKey: Self.legacyMenuBarPinKey)) {
            self.menuBarPins = [legacy]
            defaults.removeObject(forKey: Self.legacyMenuBarPinKey)
        } else {
            self.menuBarPins = []
        }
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
                refreshHistory(providerId: provider.id)
            }
        }
        // O holder só é povoado depois de `self` estar inteiro (o `didSet` não roda para
        // atribuições feitas dentro do `init`).
        UsageColorScaleHolder.current = usageColorScale
        AccountDirectoryHolder.current = AccountDirectory(accounts: accounts)
        AppLanguage.current = language ?? .automatic()
        for providerId in seededForecastProviderIds {
            Task { [weak self] in
                await self?.recomputeForecasts(providerId: providerId)
            }
        }
        scheduler.onResult = { [weak self] result in
            Task { @MainActor in self?.apply(result) }
        }
    }

    func togglePin(providerId: String, windowLabel: String) {
        let pin = MenuBarPin(providerId: providerId, windowLabel: windowLabel)
        if let index = menuBarPins.firstIndex(of: pin) {
            menuBarPins.remove(at: index)
        } else {
            menuBarPins.append(pin)
        }
    }

    func isPinned(providerId: String, windowLabel: String) -> Bool {
        menuBarPins.contains(MenuBarPin(providerId: providerId, windowLabel: windowLabel))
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
    /// pinos, slots, ordem e estado publicado. Contas presas a um app instalado recusam.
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

        let cleaned = AccountRemoval.cleanup(
            removedIds: removed,
            pins: menuBarPins,
            slots: [notchLeadingSlot, notchTrailingSlot, notchBottomSlot, menuBarSlot, popoverHeroSlot],
            order: providerOrder
        )
        if cleaned.pins != menuBarPins { menuBarPins = cleaned.pins }
        if cleaned.slots[0] != notchLeadingSlot { notchLeadingSlot = cleaned.slots[0] }
        if cleaned.slots[1] != notchTrailingSlot { notchTrailingSlot = cleaned.slots[1] }
        if cleaned.slots[2] != notchBottomSlot { notchBottomSlot = cleaned.slots[2] }
        if cleaned.slots[3] != menuBarSlot { menuBarSlot = cleaned.slots[3] }
        if cleaned.slots[4] != popoverHeroSlot { popoverHeroSlot = cleaned.slots[4] }
        if cleaned.order != providerOrder { providerOrder = cleaned.order }
        if case .window(let providerId, _) = forecastSlot, removed.contains(providerId) { forecastSlot = .automatic }
        if !popoverHiddenProviders.isDisjoint(with: removed) { popoverHiddenProviders.subtract(removed) }

        for providerId in ids {
            snapshotsByProvider[providerId] = nil
            lastErrors[providerId] = nil
            errorsByProvider[providerId] = nil
            errorKindByProvider[providerId] = nil
            historyByProvider[providerId] = nil
            estimatedCostByProvider[providerId] = nil
            analyticsByProvider[providerId] = nil
            analyticsLoadedAt[providerId] = nil
            analyticsLoaders[providerId] = nil
        }
        forecastsByWindow = forecastsByWindow.filter { !removed.contains($0.key.providerId) }
        for providerId in ids {
            preferences.resetAccountPreferences(instanceId: providerId)
            identityAttempted.remove(providerId)
        }

        accounts.removeAll { $0.id == id }
        preferences.accounts = accounts
    }

    /// Apelido da conta. Vazio (ou só espaços) apaga o apelido.
    func renameAccount(id: String, nickname: String?) {
        let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines)
        updateAccount(id: id) { $0.nickname = (trimmed?.isEmpty ?? true) ? nil : trimmed }
    }

    /// A cota principal desta conta — a barra grande do menu, a asa do notch e o número
    /// da barra de menu em modo automático. `nil` volta para automático.
    ///
    /// Recebe um `providerId` e não um id de conta porque quem chama é a linha do
    /// popover, que só conhece o provedor (e o GrokBot pertence à conta do Cursor dele —
    /// o diretório resolve isso).
    func setPrimaryWindow(providerId: String, windowLabel: String?) {
        guard let account = AccountDirectory(accounts: accounts).account(forProviderId: providerId)
        else { return }
        let trimmed = windowLabel?.trimmingCharacters(in: .whitespacesAndNewlines)
        updateAccount(id: account.id) {
            $0.primaryWindowLabel = (trimmed?.isEmpty ?? true) ? nil : trimmed
        }
    }

    /// A escolha vigente, `nil` = automático. As views leem por aqui (e não pelo
    /// `AccountDirectoryHolder`) para recompor no mesmo quadro em que a conta muda.
    func primaryWindowLabel(forProviderId id: String) -> String? {
        AccountDirectory(accounts: accounts).primaryWindowLabel(forProviderId: id)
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

    /// A successful read used to validate a new key is already a real snapshot.
    /// Publish it after enrollment instead of polling every provider again.
    func recordValidatedSnapshot(_ snapshot: ProviderSnapshot) {
        guard accounts.contains(where: { $0.id == snapshot.providerId }),
              registry.providers.contains(where: { $0.id == snapshot.providerId }) else { return }
        try? storage?.save(snapshot)
        apply(SchedulerFetchResult(providerId: snapshot.providerId, outcome: .success(snapshot)))
    }

    /// O único número da barra de menu — o do slot escolhido, ou o mais crítico quando
    /// o slot é automático.
    var menuBarSegment: MenuBarSegment {
        MenuBarLabelModel.segment(
            slot: menuBarSlot,
            pins: menuBarPins,
            snapshots: snapshotsByProvider,
            hasAnyError: !errorsByProvider.isEmpty
        )
    }

    /// As duas asas do notch fechado. Resolvidas juntas para que, em automático, elas não
    /// mostrem a mesma cota dos dois lados.
    var notchWings: (leading: MenuBarSegment?, trailing: MenuBarSegment?) {
        let pair = QuotaSlotResolver.wings(
            leading: notchLeadingSlot,
            trailing: notchTrailingSlot,
            pins: menuBarPins,
            snapshots: snapshotsByProvider,
            providerOrder: orderedProviders.map(\.id)
        )
        return (pair.leading.map(MenuBarLabelModel.segment(for:)),
                pair.trailing.map(MenuBarLabelModel.segment(for:)))
    }

    /// A barra fina da borda inferior do notch fechado. `nil` quando não há nenhuma
    /// janela com percentual — a barra some em vez de inventar um preenchimento.
    var notchBottomBar: NotchBottomBar? {
        QuotaSlotResolver.bottomBar(
            slot: notchBottomSlot,
            pins: menuBarPins,
            snapshots: snapshotsByProvider,
            providerOrder: orderedProviders.map(\.id)
        )
    }

    /// As janelas que os `Picker`s das Preferências oferecem, além de "Automático".
    var availableQuotaSlots: [QuotaSlot] {
        QuotaSlotResolver.availableWindows(
            snapshots: snapshotsByProvider,
            providerOrder: orderedProviders.map(\.id)
        )
    }

    /// Janelas que podem alimentar uma previsão, na mesma ordem estável da lista de
    /// provedores. Ao contrário de `availableQuotaSlots`, não inclui 5h, saldo, shapes
    /// estimados ou ciclos sem um reset futuro real.
    var availableForecastSlots: [ForecastSlot] {
        let now = Date()
        let providerOrder = orderedProviders.map(\.id)
        let orderedIds = providerOrder + snapshotsByProvider.keys.sorted().filter { !providerOrder.contains($0) }
        return orderedIds.flatMap { providerId in
            (snapshotsByProvider[providerId]?.quotas ?? []).compactMap { window in
                guard UsageForecastEngine.isEligible(current: window, now: now) else { return nil }
                return ForecastSlot.window(providerId: providerId, windowLabel: window.label)
            }
        }
    }

    /// O alvo efetivamente apresentado: preferência manual quando ela ainda existe, ou a
    /// decisão automática quando a janela foi removida/transitoriamente indisponível.
    var selectedForecast: UsageForecast? {
        UsageForecastSelection.select(preferred: forecastSlot, forecasts: forecastsByWindow)
    }

    /// As cotas do painel do notch — as mesmas fechado e expandido.
    var notchEntries: [NotchQuotaEntry] {
        NotchHUDModel.entries(
            pins: menuBarPins,
            snapshots: snapshotsByProvider,
            providerOrder: orderedProviders.map(\.id)
        )
    }

    var orderedProviders: [UsageProvider] {
        let known = registry.providers
        let ids = ProviderOrder.resolved(saved: providerOrder, known: known.map(\.id))
        let byId = Dictionary(uniqueKeysWithValues: known.map { ($0.id, $0) })
        return ids.compactMap { byId[$0] }
    }

    /// `orderedProviders` menos as contas escondidas do popover. É a única lista que o
    /// popover consulta — pinos da barra, notch e Preferências continuam usando
    /// `orderedProviders` sem filtro nenhum.
    var popoverProviders: [UsageProvider] {
        orderedProviders.filter { !popoverHiddenProviders.contains($0.id) }
    }

    /// Move a conta arrastada para a posição do alvo e persiste a lista visível
    /// inteira. `false` quando o arrasto não muda nada (`PinReorder` devolve nil).
    @discardableResult
    func moveProvider(dragging: String, onto target: String) -> Bool {
        let current = orderedProviders.map(\.id)
        guard let next = PinReorder.reordered(current, dragging: dragging, onto: target) else {
            return false
        }
        providerOrder = next
        return true
    }

    /// Série sob demanda com janela arbitrária (a janela principal mostra 7 dias; o
    /// popover usa o `historyByProvider` de 24h já publicado).
    func history(providerId: String, hours: Int, now: Date = Date()) -> [UsageHistoryPoint] {
        guard let storage else { return [] }
        let since = now.addingTimeInterval(-Double(hours) * 3600)
        guard let snapshots = try? storage.snapshots(providerId: providerId, since: since) else { return [] }
        return UsageHistory.worstUsedSeries(snapshots)
    }

    /// Previsões atualmente publicadas de um provider, mantendo a ordem das janelas no
    /// snapshot atual para que listas/gráficos não mudem de posição a cada dicionário.
    func forecasts(providerId: String) -> [UsageForecast] {
        let currentIds = (snapshotsByProvider[providerId]?.quotas ?? []).map {
            ForecastWindowID(providerId: providerId, windowLabel: $0.label)
        }
        var result = currentIds.compactMap { forecastsByWindow[$0] }
        let knownIds = Set(currentIds)
        result += forecastsByWindow.values
            .filter { $0.id.providerId == providerId && !knownIds.contains($0.id) }
            .sorted { lhs, rhs in lhs.id.windowLabel < rhs.id.windowLabel }
        return result
    }

    /// Reads persisted history and performs the engine calculation off the MainActor.
    /// The captured snapshot is checked again before publication, so a slower older read
    /// cannot overwrite a newer provider fetch. Storage errors intentionally return
    /// without touching either forecasts or the provider's fetch-error presentation.
    func recomputeForecasts(providerId: String, now: Date = Date()) async {
        guard let storage, let capturedSnapshot = snapshotsByProvider[providerId] else { return }
        let since = now.addingTimeInterval(-24 * 3_600)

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

            var forecasts: [ForecastWindowID: UsageForecast] = [:]
            for window in capturedSnapshot.quotas where UsageForecastEngine.isEligible(current: window, now: now) {
                let forecast = UsageForecastEngine.forecast(
                    providerId: providerId,
                    current: window,
                    snapshots: snapshots,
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
        if let forecastAlerter, let provider = registry.providers.first(where: { $0.id == providerId }) {
            await forecastAlerter.consider(Array(recomputed.values), accountName: provider.displayName,
                                           report: { quotaReport(now: now) }, now: now)
        }
    }

    private func refreshHistory(providerId: String, now: Date = Date()) {
        guard let storage else { return }
        let since = now.addingTimeInterval(-24 * 3600)
        guard let snapshots = try? storage.snapshots(providerId: providerId, since: since) else { return }
        let series = UsageHistory.worstUsedSeries(snapshots)
        // Só publica séries plotáveis; um ponto único não desenha linha.
        historyByProvider[providerId] = series.count >= 2 ? series : []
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
            snapshotsByProvider[result.providerId] = snapshot
            lastErrors[result.providerId] = nil
            errorsByProvider[result.providerId] = nil
            errorKindByProvider[result.providerId] = nil
            refreshHistory(providerId: result.providerId)
            Task { [weak self] in
                await self?.recomputeForecasts(providerId: result.providerId)
            }
            refreshEstimatedCost(for: snapshot)
            resolveIdentityIfMissing(result.providerId)
        case .failure(let error):
            lastErrors[result.providerId] = error
            errorsByProvider[result.providerId] = error.localizedDescription
            errorKindByProvider[result.providerId] = ProviderErrorPresentation.classify(error)
            publishQuotaReport()
        }
    }
}

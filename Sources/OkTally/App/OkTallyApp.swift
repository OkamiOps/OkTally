// Sources/OkTally/App/OkTallyApp.swift
import SwiftUI
import OkTallyQuotas

@main
struct OkTallyApp: App {
    @StateObject private var appModel: AppModel
    private let preferencesStore = PreferencesStore()
    private let tokenStore: TokenStoring
    private let browserFlow: BrowserOAuthFlow
    private let manualFlow: ManualCodeOAuthFlow
    private let deviceCodeFlow: DeviceCodeFlow
    private let claudeProvider: ClaudeUsageProvider?
    private let mimoSessionStore = MiMoSessionStore()
    /// O painel do notch. Criado aqui e mantido vivo pelo `App`: ele não pertence a cena
    /// nenhuma (é uma janela flutuante própria), então precisa de um dono com o mesmo
    /// tempo de vida do app.
    private let notchController: NotchHUDController

    init() {
        let appSupportDir = NSHomeDirectory() + "/Library/Application Support/OkTally"
        try? FileManager.default.createDirectory(atPath: appSupportDir, withIntermediateDirectories: true)

        let registry = PluginRegistry()
        let preferencesStore = PreferencesStore()
        let storage = DatabaseRecovery.open(appSupportDir + "/usage.sqlite") { try SQLiteStorage(path: $0) }
            ?? (try! SQLiteStorage(path: ":memory:"))
        let tokenHistory = DatabaseRecovery.open(appSupportDir + "/token-history.sqlite") { try TokenHistoryStore(path: $0) }
        // Retention: the snapshots table grows on every poll (~2.3k rows/dia com 8
        // providers); 30 dias completos cobrem qualquer janela de cota exibida com folga.
        // Dali para trás fica uma leitura por dia.
        try? storage.prune(olderThan: Date().addingTimeInterval(-30 * 24 * 3600))
        let alertEngine = AlertEngine(
            percentThresholds: { preferencesStore.alertPercentThresholds },
            lowBalanceLimit: { Decimal(preferencesStore.alertLowBalanceThreshold) },
            isEnabled: { preferencesStore.alertsEnabled }
        )
        let notificationSender = UNNotificationSender()
        let alertDispatcher = AlertDispatcher(sender: notificationSender)
        let scheduler = Scheduler(
            registry: registry,
            storage: storage,
            alertEngine: alertEngine,
            alertDispatcher: alertDispatcher,
            thresholdsProvider: { _ in [:] }
        )

        // Antes de qualquer outra leitura do Keychain: ver `KeychainDialogs`.
        KeychainAccessUpgrade(vault: KeychainVault(), defaults: .standard,
                              requirement: CodeIdentity.designatedRequirement()).run()
        let tokenStore = KeychainTokenStore()
        let oauthManager = OAuthManager(store: tokenStore)
        let browserFlow = BrowserOAuthFlow(manager: oauthManager)
        let manualFlow = ManualCodeOAuthFlow(manager: oauthManager)
        let deviceCodeFlow = DeviceCodeFlow(tokenStore: tokenStore)
        self.tokenStore = tokenStore
        self.browserFlow = browserFlow
        self.manualFlow = manualFlow
        self.deviceCodeFlow = deviceCodeFlow

        // O registry nasce das contas persistidas. Sem nenhuma conta extra, isto rende
        // exatamente os mesmos ids, na mesma ordem e com os mesmos nomes de antes.
        let factory = ProviderFactory(dependencies: .init(
            oauthManager: oauthManager,
            tokenStore: tokenStore,
            preferences: preferencesStore,
            mimoSessionStore: mimoSessionStore
        ))
        let accounts = preferencesStore.accounts
        for account in accounts {
            factory.providers(for: account, all: accounts).forEach(registry.register)
        }
        // O import do login do Claude Code CLI só semeia a conta legada — e só se ela
        // ainda existe na lista (o dono pode tê-la removido).
        let claudeProvider = registry.providers
            .first { $0.id == AccountKind.claude.rawValue }
            .flatMap { ($0 as? LabeledProvider)?.base as? ClaudeUsageProvider }
        claudeProvider?.importLegacyCredentialsIfAvailable(credentialProvider: ClaudeCredentialProvider(
            keychainReader: KeychainCredentialReader(allowInteraction: false)
        ))
        self.claudeProvider = claudeProvider

        let pricingEngine = PricingEngine(source: OpenRouterPricingSource())
        let model = AppModel(registry: registry, scheduler: scheduler, storage: storage, tokenHistory: tokenHistory, pricingEngine: pricingEngine,
                             preferences: preferencesStore)
        model.providerFactory = { account in factory.providers(for: account, all: preferencesStore.accounts) }
        model.credentialEraser = { account in try Self.eraseCredential(of: account, tokenStore: tokenStore, preferences: preferencesStore) }
        let emailResolver = AccountEmailResolver(
            tokenStore: tokenStore,
            oauthManager: oauthManager,
            claudeProfile: ClaudeProfileClient(),
            cursorEmail: { CursorTokenReader().readEmail() },
            antigravityEmail: { AntigravityTokenReader().readEmail() },
            apiKey: { preferencesStore.apiKey(instanceId: $0) },
            openRouterKeyLabel: { await OpenRouterAPIClient().fetchKeyLabel(apiKey: $0) },
            googleUserInfoEmail: { await AntigravityOAuth.fetchUserInfoEmail(accessToken: $0) },
            cursorEmailForToken: { await CursorAccountAPI.fetchEmail(accessToken: $0) }
        )
        model.identityResolver = { account in await emailResolver.resolve(account) }
        let codexAnalyticsFetcher = CodexAnalyticsFetcher()
        let cursorAnalyticsFetcher = CursorAnalyticsFetcher()
        let devinScanner = DevinLocalUsageScanner()
        // Fontes locais: leitura de disco potencialmente pesada (o corpus do Claude Code
        // passa de centenas de MB no primeiro parse) — sempre fora da main thread.
        let claudeScanner = ClaudeLocalUsageScanner()
        let openCodeAnalyticsEstimator = OpenCodeLocalEstimator()
        // Codex tem analytics pela API da CONTA, então cada conta Codex ganha o seu. Claude
        // e OpenCode leem disco local, que é da máquina inteira: só a conta legada fica
        // com eles — numa segunda conta seriam os mesmos números repetidos.
        let analyticsLoader: (AccountInstance) -> (() async -> TokenAnalytics?)? = { account in
            let id = account.id
            switch account.kind {
            case .codex:
                return {
                    guard let accessToken = try? await oauthManager.validAccessToken(
                        providerId: id, config: CodexOAuth.config.forInstance(id)
                    ) else { return nil }
                    let accountId = tokenStore.load(providerId: id)?.extra["account_id"]
                    return try? await codexAnalyticsFetcher.fetch(accessToken: accessToken, accountId: accountId)
                }
            case .cursor:
                let source: CursorTokenReading = AccountID.isLegacy(id)
                    ? CursorSessionSource()
                    : KeychainCursorTokenSource(instanceId: id, tokenStore: tokenStore)
                return {
                    guard let accessToken = source.readAccessToken() else { return nil }
                    return await cursorAnalyticsFetcher.fetch(accessToken: accessToken)
                }
            case .claude where AccountID.isLegacy(id):
                return {
                    guard let analytics = await Task.detached(priority: .utility) { claudeScanner.analytics() }.value else { return nil }
                    guard let details = analytics.usageDetails, !details.isEmpty else { return analytics }
                    // Claude não informa custo de assinatura. Quando a tabela pública
                    // conhece o modelo, calculamos equivalência de API e marcamos como tal.
                    try? await pricingEngine.refreshIfStale()
                    guard let amount = await pricingEngine.estimatedCost(for: details), amount > 0 else { return analytics }
                    return analytics.withCost(AnalyticsCostSummary(amountUSD: amount, kind: .apiEquivalent, period: .last30Days))
                }
            case .devin where AccountID.isLegacy(id):
                return { await Task.detached(priority: .utility) { devinScanner.analytics() }.value }
            case .opencode where AccountID.isLegacy(id):
                return {
                    await Task.detached(priority: .utility) {
                        let buckets = openCodeAnalyticsEstimator.dailyTokens(windowDays: 365, now: Date()) ?? []
                        // O banco oficial do OpenCode já acumula custo real por sessão.
                        // Usar esse número corrige a estimativa anterior, que precificava
                        // tokens de novo pela tabela pública mesmo quando o custo medido existia.
                        let measured = openCodeAnalyticsEstimator.spentInCurrentWindow(windowHours: 720, now: Date())
                        // `session` existe mesmo quando não há linhas na janela; zero nesse
                        // caso significa ausência de evidência, não custo medido.
                        let cost = measured.flatMap { $0 > 0 ? AnalyticsCostSummary(amountUSD: $0, kind: .metered, period: .last30Days) : nil }
                        return buckets.isEmpty && cost == nil ? nil : TokenAnalytics(cost: cost, dailyBuckets: buckets)
                    }.value
                }
            default:
                return nil
            }
        }
        for account in accounts {
            if let loader = analyticsLoader(account) { model.analyticsLoaders[account.id] = loader }
        }
        model.analyticsLoaderFactory = analyticsLoader
        _appModel = StateObject(wrappedValue: model)

        let notchController = NotchHUDController(appModel: model, preferences: preferencesStore, isEnabled: { preferencesStore.notchHUDEnabled })
        self.notchController = notchController

        if SparkleUpdateEngine.canUpdate(bundleAt: Bundle.main.bundleURL) {
            model.updates = UpdateController(
                engine: SparkleUpdateEngine(), defaults: .standard, currentVersion: model.currentVersion,
                isQuiet: { !notchController.isExpanded && QuietMoment.isQuiet(windows: NSApp.windows) }
            )
        }

        model.quotaReportFile = QuotaReport.fileURL
        model.forecastAlerter = ForecastAlerter(sender: notificationSender, defaults: .standard, isEnabled: {
            preferencesStore.alertsEnabled && preferencesStore.warnsBeforeRunningOut
        })
        if SystemLoginItem.canStay(bundleAt: Bundle.main.bundleURL) {
            model.loginItem = LoginItemController(item: SystemLoginItem(), defaults: .standard)
        }

        Task { await notificationSender.requestAuthorizationIfNeeded() }
        model.start()
        // Depois do launch, não durante o `init`: criar uma janela flutuante antes de o
        // NSApp terminar de subir deixa o painel fora da tela (as métricas do notch ainda
        // não estão disponíveis). Se o app já estiver ativo — recarga do SwiftUI —
        // começamos na hora.
        let afterLaunch: @MainActor () -> Void = {
            notchController.start()
            model.updates?.start()
        }
        if NSApp?.isRunning == true {
            Task { @MainActor in afterLaunch() }
        } else {
            NotificationCenter.default.addObserver(
                forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main
            ) { _ in
                Task { @MainActor in afterLaunch() }
            }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(appModel: appModel)
        } label: {
            MenuBarExtraLabel(appModel: appModel)
        }
        .menuBarExtraStyle(.window)

        Window(L("OkTally — Visão geral"), id: "main") {
            MainWindowView(appModel: appModel)
        }
        .defaultSize(width: 860, height: 560)

        Settings {
            PreferencesView(
                preferencesStore: preferencesStore,
                tokenStore: tokenStore,
                browserFlow: browserFlow,
                manualFlow: manualFlow,
                deviceCodeFlow: deviceCodeFlow,
                mimoSessionStore: mimoSessionStore,
                appModel: appModel,
                onImportClaudeLegacy: { claudeProvider?.importLegacyCredentialsIfAvailable() ?? false },
                onNotchPreferenceChanged: { notchController.refresh() }
            )
        }
        .defaultSize(width: 900, height: 620)
        .windowResizability(.contentMinSize)
    }

    /// O rótulo da barra como VIEW, e não como `Image` solta no closure.
    ///
    /// É o que dá acesso ao `colorScheme` do ambiente — a barra de menu do macOS segue a
    /// aparência do sistema, e o rótulo é um bitmap não-template que ninguém adapta por
    /// nós (ver `MenuBarInk`). Como o ambiente muda quando o sistema troca de tema, a
    /// imagem é remontada na hora, sem reiniciar o app.
    private struct MenuBarExtraLabel: View {
        @ObservedObject var appModel: AppModel
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            Image(nsImage: MenuBarLabelRenderer.image(for: appModel.menuBarSegment,
                                                      onDarkBar: colorScheme == .dark))
        }
    }

    /// Apaga a credencial de uma conta removida. Contas OAuth guardam o token no
    /// Keychain sob o próprio id; as de chave de API, no Keychain de segredos.
    private static func eraseCredential(of account: AccountInstance, tokenStore: TokenStoring, preferences: PreferencesStore) throws {
        switch account.kind {
        case .openrouter, .minimax, .opencode, .deepseek, .metaAPI, .kimiAPI, .zai, .zaiAPI, .mistral, .mistralAPI, .qwen:
            try preferences.setAPIKey(nil, instanceId: account.id)
        default:
            try tokenStore.delete(providerId: account.id)
        }
    }
}

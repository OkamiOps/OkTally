import Foundation

protocol KeyValueStore {
    func string(forKey key: String) -> String?
    func set(_ value: String?, forKey key: String)
    func double(forKey key: String) -> Double
    func set(_ value: Double, forKey key: String)
}

extension UserDefaults: KeyValueStore {
    func set(_ value: String?, forKey key: String) {
        set(value as Any?, forKey: key)
    }
}

final class PreferencesStore {
    private let store: KeyValueStore
    private let secretStore: SecretStoring

    private enum Keys {
        // Legacy UserDefaults locations for the 4 API keys below. No longer written to —
        // kept only as migration sources (see `migratedSecret`) so an owner upgrading
        // from an older build doesn't lose a key they already entered.
        static let openRouterAPIKey = "openRouterAPIKey"
        static let mimoAPIKey = "mimoAPIKey"
        static let minimaxAPIKey = "minimaxAPIKey"
        static let openCodeAPIKey = "openCodeAPIKey"

        static let mimoMonthlyAllowanceCredits = "mimoMonthlyAllowanceCredits"
        static let mimoUsedCredits = "mimoUsedCredits"
        static let minimaxRegionRaw = "minimaxRegionRaw"
        static let alertsEnabled = "alertsEnabled"
        static let warnsBeforeRunningOut = "warnsBeforeRunningOut"
        static let notchHUDEnabled = "notchHUDEnabled"
        static let menuBarSlot = "menuBarSlot"
        static let notchLeadingSlot = "notchLeadingSlot"
        static let notchTrailingSlot = "notchTrailingSlot"
        static let usageColorScale = "usageColorScale"
        static let alertPercentThresholds = "alertPercentThresholds"
        static let alertLowBalanceThreshold = "alertLowBalanceThreshold"
        static let providerOrder = "providerOrder"
        static let popoverHiddenProviders = "popoverHiddenProviders"
        static let accounts = "accounts.v1"
        static let removedAccounts = "accounts.removed"
        static let language = "language"
        static let theme = "theme"
        static let textSizes = "textSizes"
        static let colorsBy = "colorsBy"
        static let accountPaints = "accountPaints"
        static let accountSort = "accountSort"
        static let islandSetup = "surface.island"
        static let barSetup = "surface.bar"
        static let islandOpensOnClick = "islandOpensOnClick"
        static let islandOnEveryScreen = "islandOnEveryScreen"
        static let islandTellsNews = "islandTellsNews"
        static let alertKinds = "alertKinds"
        static let mutedAlerts = "mutedAlerts"
        static let isWelcoming = "welcome.pending"
        static func refreshInterval(_ providerId: String) -> String { "refreshInterval.\(providerId)" }
        /// Região do MiniMax de uma conta EXTRA. A legada continua em `minimaxRegionRaw`.
        static func minimaxRegionRaw(_ instanceId: String) -> String { "minimaxRegionRaw.\(instanceId)" }
        /// Posição horizontal da ilha, POR TELA. A chave carrega o id do display porque
        /// o dono tem dois monitores lado a lado e arrasta a pílula para lugares
        /// diferentes em cada um; uma chave só faria a segunda tela desfazer a primeira.
        static func islandFraction(_ screenId: String) -> String { "islandFraction.\(screenId)" }
    }

    /// Keychain namespace per provider (`com.oktally.app.apikey.<id>` via
    /// `KeychainSecretStore`) — distinct from `UsageProvider.id` only coincidentally
    /// matching it; kept as its own table in case they ever diverge.
    private enum SecretProviderId {
        static let openRouter = "openrouter"
        static let mimo = "mimo"
        static let minimax = "minimax"
        static let openCode = "opencode"
    }

    init(store: KeyValueStore = UserDefaults.standard, secretStore: SecretStoring = KeychainSecretStore()) {
        self.store = store
        self.secretStore = secretStore
    }

    /// API keys are secrets and belong in the Keychain, not `UserDefaults` (see
    /// `SecretStoring`'s doc comment). This reads from the Keychain first; if nothing is
    /// there yet but an older build left a plaintext value in `UserDefaults`, it's moved
    /// into the Keychain and wiped from `UserDefaults` on the spot — a silent one-time
    /// migration, invisible to the caller.
    private func migratedSecret(providerId: String, legacyKey: String) -> String? {
        if let current = secretStore.load(providerId: providerId) { return current }
        guard let legacy = store.string(forKey: legacyKey), !legacy.isEmpty else { return nil }
        // Only scrub the legacy UserDefaults copy once the Keychain write actually
        // succeeds. If `save` throws (Keychain locked, denied ACL, unsigned-build
        // access-group mismatch, etc.), keep `legacy` in UserDefaults so the value
        // isn't lost — the caller still gets it back this call, and migration will be
        // retried on the next read.
        do {
            try secretStore.save(legacy, providerId: providerId)
            store.set(nil, forKey: legacyKey)
        } catch {
            return legacy
        }
        return legacy
    }

    private func setSecret(_ value: String?, providerId: String, legacyKey: String) throws {
        if let value, !value.isEmpty {
            // Write to the Keychain first; only scrub the legacy plaintext location once
            // the write has actually succeeded, so a failed save never destroys the only
            // remaining copy of the key.
            try secretStore.save(value, providerId: providerId)
        } else {
            try secretStore.delete(providerId: providerId)
        }
        store.set(nil, forKey: legacyKey)
    }

    var openRouterAPIKey: String? {
        migratedSecret(providerId: SecretProviderId.openRouter, legacyKey: Keys.openRouterAPIKey)
    }

    /// Throwing setter (rather than a computed-property `set`) so a failed Keychain
    /// write can be surfaced to the caller instead of being silently swallowed — see
    /// `setSecret`.
    func setOpenRouterAPIKey(_ value: String?) throws {
        try setSecret(value, providerId: SecretProviderId.openRouter, legacyKey: Keys.openRouterAPIKey)
    }

    var mimoAPIKey: String? {
        migratedSecret(providerId: SecretProviderId.mimo, legacyKey: Keys.mimoAPIKey)
    }

    func setMimoAPIKey(_ value: String?) throws {
        try setSecret(value, providerId: SecretProviderId.mimo, legacyKey: Keys.mimoAPIKey)
    }

    /// The user-entered monthly Token Plan allowance (in Credits). `nil` means the
    /// owner hasn't configured it yet — MiMo exposes no API-key-authenticated quota
    /// endpoint (confirmed by source; see docs/superpowers/research/plan2-mimo.md),
    /// so this value only ever comes from manual entry in Preferences.
    var mimoMonthlyAllowanceCredits: Double? {
        get { store.string(forKey: Keys.mimoMonthlyAllowanceCredits).flatMap(Double.init) }
        set { store.set(newValue.map { String($0) }, forKey: Keys.mimoMonthlyAllowanceCredits) }
    }

    /// Credits used so far this month, manually updated by the owner. Defaults to 0.
    var mimoUsedCredits: Double {
        get { store.double(forKey: Keys.mimoUsedCredits) }
        set { store.set(newValue, forKey: Keys.mimoUsedCredits) }
    }

    var minimaxAPIKey: String? {
        migratedSecret(providerId: SecretProviderId.minimax, legacyKey: Keys.minimaxAPIKey)
    }

    func setMinimaxAPIKey(_ value: String?) throws {
        try setSecret(value, providerId: SecretProviderId.minimax, legacyKey: Keys.minimaxAPIKey)
    }

    /// Stores `"global"`/`"china"`; defaults to `"global"` when unset. Not a secret, stays
    /// in UserDefaults.
    var minimaxRegionRaw: String? {
        get { store.string(forKey: Keys.minimaxRegionRaw) ?? "global" }
        set { store.set(newValue, forKey: Keys.minimaxRegionRaw) }
    }

    var openCodeAPIKey: String? {
        migratedSecret(providerId: SecretProviderId.openCode, legacyKey: Keys.openCodeAPIKey)
    }

    func setOpenCodeAPIKey(_ value: String?) throws {
        try setSecret(value, providerId: SecretProviderId.openCode, legacyKey: Keys.openCodeAPIKey)
    }

    // MARK: - Chave de API por conta

    /// Onde a chave legada de cada tipo morava no `UserDefaults` (fonte de migração).
    private static func legacyKey(for kind: AccountKind) -> String? {
        switch kind {
        case .openrouter: return Keys.openRouterAPIKey
        case .minimax: return Keys.minimaxAPIKey
        case .opencode: return Keys.openCodeAPIKey
        case .mimo: return Keys.mimoAPIKey
        default: return nil
        }
    }

    /// A chave de API de uma conta. A conta legada (`openrouter`) passa pelo mesmo
    /// caminho de sempre — inclusive a migração do `UserDefaults` —, então quem nunca
    /// adicionou conta continua lendo exatamente o mesmo item do Keychain. Contas extras
    /// têm item próprio (`com.oktally.app.apikey.<id>`), sem legado nenhum.
    func apiKey(instanceId: String) -> String? {
        guard AccountID.isLegacy(instanceId) else { return secretStore.load(providerId: instanceId) }
        guard let kind = AccountID.kind(of: instanceId), let legacyKey = Self.legacyKey(for: kind) else {
            return secretStore.load(providerId: instanceId)
        }
        return migratedSecret(providerId: instanceId, legacyKey: legacyKey)
    }

    /// Grava (ou, com `nil`/vazio, apaga) a chave de uma conta. Lança se o Keychain recusar.
    func setAPIKey(_ value: String?, instanceId: String) throws {
        if AccountID.isLegacy(instanceId),
           let kind = AccountID.kind(of: instanceId), let legacyKey = Self.legacyKey(for: kind) {
            try setSecret(value, providerId: instanceId, legacyKey: legacyKey)
            return
        }
        if let value, !value.isEmpty {
            try secretStore.save(value, providerId: instanceId)
        } else {
            try secretStore.delete(providerId: instanceId)
        }
    }

    /// Região do MiniMax por conta: a legada lê a chave de sempre; extras têm a própria
    /// e começam em `"global"`.
    func minimaxRegionRaw(instanceId: String) -> String {
        guard !AccountID.isLegacy(instanceId) else { return minimaxRegionRaw ?? "global" }
        return store.string(forKey: Keys.minimaxRegionRaw(instanceId)) ?? "global"
    }

    func setMinimaxRegionRaw(_ raw: String, instanceId: String) {
        if AccountID.isLegacy(instanceId) {
            minimaxRegionRaw = raw
        } else {
            store.set(raw, forKey: Keys.minimaxRegionRaw(instanceId))
        }
    }

    /// Esquece as preferências próprias de uma conta removida. O id legado é reaproveitado
    /// quando o dono adiciona o tipo de novo, então nada da conta antiga pode sobrar.
    /// Credencial fica de fora — quem apaga é o `credentialEraser`.
    func resetAccountPreferences(instanceId: String) {
        // Intervalo: 0 é lido como "não configurado" (`refreshInterval(for:default:)`).
        store.set(0, forKey: Keys.refreshInterval(instanceId))
        if AccountID.kind(of: instanceId) == .minimax {
            store.set(nil, forKey: AccountID.isLegacy(instanceId) ? Keys.minimaxRegionRaw : Keys.minimaxRegionRaw(instanceId))
        }
    }

    // MARK: - Notch

    /// Painel do notch ligado. Ligado por padrão (mesma convenção de `alertsEnabled`:
    /// só a string "false" desliga, então nunca ter salvado nada vale como ligado).
    ///
    /// Desligar não é só esconder: o controller destrói a janela flutuante. Quem projeta
    /// a tela, grava vídeo ou simplesmente não quer nada morando no notch fica com a barra
    /// de menu sozinha, que continua completa.
    var notchHUDEnabled: Bool {
        get { store.string(forKey: Keys.notchHUDEnabled) != "false" }
        set { store.set(newValue ? "true" : "false", forKey: Keys.notchHUDEnabled) }
    }

    /// Onde o dono largou a ilha nesta tela, como FRAÇÃO de 0 a 1 da largura — nunca em
    /// pontos.
    ///
    /// A fração é o que sobrevive: trocar a resolução, girar a tela ou plugar outro
    /// monitor com o mesmo id reposiciona a pílula proporcionalmente, enquanto um valor em
    /// pontos jogaria ela para fora da tela. `nil` = nunca arrastada, e quem lê usa o
    /// centro.
    func islandFraction(screenId: String) -> Double? {
        store.string(forKey: Keys.islandFraction(screenId)).flatMap(Double.init)
    }

    func setIslandFraction(_ value: Double?, screenId: String) {
        store.set(value.map { String($0) }, forKey: Keys.islandFraction(screenId))
    }

    // MARK: - Escolhas de versões anteriores

    // Até a 0.13 escolhia-se uma cota para cada lado do notch e uma para a barra. Só servem para
    // montar `islandSetup` e `barSetup` de quem atualiza.
    var menuBarSlot: QuotaSlot {
        get { QuotaSlot(stored: store.string(forKey: Keys.menuBarSlot)) }
        set { store.set(newValue.stored.isEmpty ? nil : newValue.stored, forKey: Keys.menuBarSlot) }
    }

    var notchLeadingSlot: QuotaSlot {
        get { QuotaSlot(stored: store.string(forKey: Keys.notchLeadingSlot)) }
        set { store.set(newValue.stored.isEmpty ? nil : newValue.stored, forKey: Keys.notchLeadingSlot) }
    }

    var notchTrailingSlot: QuotaSlot {
        get { QuotaSlot(stored: store.string(forKey: Keys.notchTrailingSlot)) }
        set { store.set(newValue.stored.isEmpty ? nil : newValue.stored, forKey: Keys.notchTrailingSlot) }
    }

    // MARK: - Escala de cor do uso

    /// As paradas da escala de cor, na codificação estável do próprio tipo
    /// (`"7:F5384A,23:FF9D00,…"`). Nada gravado — ou gravado inválido — vale como o
    /// padrão ditado pelo dono: uma escala quebrada tiraria a cor do app inteiro, então
    /// o parser recusa o lixo em silêncio em vez de propagá-lo.
    var usageColorScale: UsageColorScale {
        get { UsageColorScale(encoded: store.string(forKey: Keys.usageColorScale)) ?? .standard }
        set { store.set(newValue.encoded, forKey: Keys.usageColorScale) }
    }

    // MARK: - Alert preferences

    /// Master switch for quota notifications. Defaults to enabled.
    var alertsEnabled: Bool {
        get { store.string(forKey: Keys.alertsEnabled) != "false" }
        set { store.set(newValue ? "true" : "false", forKey: Keys.alertsEnabled) }
    }

    /// Avisar quando o ritmo de uso diz que a cota acaba antes de renovar. Ligado por padrão.
    var warnsBeforeRunningOut: Bool {
        get { store.string(forKey: Keys.warnsBeforeRunningOut) != "false" }
        set { store.set(newValue ? "true" : "false", forKey: Keys.warnsBeforeRunningOut) }
    }

    /// Os avisos ligados. Quem vem de antes tinha uma chave geral e outra para o ritmo.
    var alertKinds: Set<AlertKind> {
        get {
            if let saved = json(Keys.alertKinds, as: Set<AlertKind>.self) { return saved }
            guard alertsEnabled else { return [] }
            var kinds: Set<AlertKind> = [.pace, .low, .back, .balance, .signedOut]
            if !warnsBeforeRunningOut { kinds.remove(.pace) }
            if alertPercentThresholds.isEmpty { kinds.remove(.low) }
            return kinds
        }
        set { setJSON(newValue, Keys.alertKinds) }
    }

    /// `AlertSettings.key`: um aviso calado numa conta.
    var mutedAlerts: Set<String> {
        get { json(Keys.mutedAlerts, as: Set<String>.self) ?? [] }
        set { setJSON(newValue.isEmpty ? nil : newValue, Keys.mutedAlerts) }
    }

    /// Percentage crossings that trigger a notification, as fractions (0.7 = 70% usado).
    /// Persisted as a comma-joined string; unset means the historical defaults. An empty
    /// string is a deliberate "no percentage alerts" choice and round-trips as [].
    var alertPercentThresholds: [Double] {
        get {
            guard let raw = store.string(forKey: Keys.alertPercentThresholds) else {
                return [0.7, 0.9, 1.0]
            }
            return raw.split(separator: ",").compactMap { Double($0) }
        }
        set { store.set(newValue.map { String($0) }.joined(separator: ","), forKey: Keys.alertPercentThresholds) }
    }

    /// Balance (em USD) abaixo do qual providers de saldo disparam alerta.
    var alertLowBalanceThreshold: Double {
        get {
            let stored = store.double(forKey: Keys.alertLowBalanceThreshold)
            return stored > 0 ? stored : 5.0
        }
        set { store.set(newValue, forKey: Keys.alertLowBalanceThreshold) }
    }

    func refreshInterval(for providerId: String, default defaultValue: TimeInterval) -> TimeInterval {
        let stored = store.double(forKey: Keys.refreshInterval(providerId))
        return stored > 0 ? stored : defaultValue
    }

    func setRefreshInterval(_ interval: TimeInterval, for providerId: String) {
        store.set(interval, forKey: Keys.refreshInterval(providerId))
    }

    /// Ordem das contas escolhida pelo dono. Array vazio = nunca escolheu, e quem
    /// lê usa `ProviderOrder.defaultIDs`. Separador `\u{2}` — o mesmo dos pins da
    /// barra — porque os ids são tokens simples sem esse caractere.
    var providerOrder: [String] {
        get {
            guard let raw = store.string(forKey: Keys.providerOrder), !raw.isEmpty else { return [] }
            return raw.split(separator: "\u{2}", omittingEmptySubsequences: true).map(String.init)
        }
        set {
            store.set(newValue.isEmpty ? nil : newValue.joined(separator: "\u{2}"), forKey: Keys.providerOrder)
        }
    }

    /// Contas escondidas do popover — o dono continua acompanhando-as pelos pinos, pelo
    /// notch e pelos alertas, só não quer vê-las na lista do menu do OkTally. Mesma
    /// codificação de `providerOrder` (separador `\u{2}`); conjunto vazio = nunca
    /// escondeu nada, então não grava nada.
    var popoverHiddenProviders: Set<String> {
        get {
            guard let raw = store.string(forKey: Keys.popoverHiddenProviders), !raw.isEmpty else { return [] }
            return Set(raw.split(separator: "\u{2}", omittingEmptySubsequences: true).map(String.init))
        }
        set {
            store.set(newValue.isEmpty ? nil : newValue.joined(separator: "\u{2}"), forKey: Keys.popoverHiddenProviders)
        }
    }
    // MARK: - Idioma

    /// O idioma escolhido. `nil` = o do sistema (`AppLanguage.automatic`).
    var language: AppLanguage? {
        get { store.string(forKey: Keys.language).flatMap(AppLanguage.init) }
        set { store.set(newValue?.rawValue, forKey: Keys.language) }
    }

    // MARK: - Aparência

    var theme: Display.Theme {
        get { store.string(forKey: Keys.theme).flatMap(Display.Theme.init) ?? .automatic }
        set { store.set(newValue.rawValue, forKey: Keys.theme) }
    }

    /// Quem não está aqui usa o tamanho de sempre.
    var textSizes: [ScreenKind: TextSize] {
        get {
            let saved = json(Keys.textSizes, as: [String: String].self) ?? [:]
            return Dictionary(uniqueKeysWithValues: ScreenKind.allCases.compactMap { kind in saved[kind.rawValue].flatMap(TextSize.init).map { (kind, $0) } })
        }
        set { setJSON(Dictionary(uniqueKeysWithValues: newValue.map { ($0.rawValue, $1.rawValue) }), Keys.textSizes) }
    }

    var colorsBy: Display.ColorsBy {
        get { store.string(forKey: Keys.colorsBy).flatMap(Display.ColorsBy.init) ?? .account }
        set { store.set(newValue.rawValue, forKey: Keys.colorsBy) }
    }

    /// As cores trocadas à mão. Quem não está aqui usa a do provedor.
    var accountPaints: [String: AccountPaint] {
        get { (json(Keys.accountPaints, as: [String: String].self) ?? [:]).compactMapValues(AccountPaint.init(stored:)) }
        set { setJSON(newValue.isEmpty ? nil : newValue.mapValues(\.stored), Keys.accountPaints) }
    }

    /// A tela de primeira vez ainda não foi respondida. Quem já usava o app nunca a vê.
    var isWelcoming: Bool {
        get { store.string(forKey: Keys.isWelcoming) == "true" }
        set { store.set(newValue ? "true" : nil, forKey: Keys.isWelcoming) }
    }

    var accountSort: AccountSort {
        get { store.string(forKey: Keys.accountSort).flatMap(AccountSort.init) ?? .mine }
        set { store.set(newValue.rawValue, forKey: Keys.accountSort) }
    }

    // MARK: - Ilha e barra de menu

    /// Quem vem de uma versão anterior escolhia uma cota para cada lado do notch; as duas viram as
    /// contas da ilha.
    var islandSetup: SurfaceSetup {
        get { json(Keys.islandSetup, as: SurfaceSetup.self) ?? migrated([notchLeadingSlot, notchTrailingSlot], into: .island) }
        set { setJSON(newValue, Keys.islandSetup) }
    }

    var barSetup: SurfaceSetup {
        get { json(Keys.barSetup, as: SurfaceSetup.self) ?? migrated([menuBarSlot], into: .bar) }
        set { setJSON(newValue, Keys.barSetup) }
    }

    private func migrated(_ slots: [QuotaSlot], into setup: SurfaceSetup) -> SurfaceSetup {
        var setup = setup
        setup.picks = []
        for slot in slots {
            switch slot {
            case .automatic:
                if !setup.picks.contains(SurfaceSetup.worst) { setup.picks.append(SurfaceSetup.worst) }
            case .window(let id, let label):
                if !setup.picks.contains(id) { setup.picks.append(id) }
                if label.contains("5h") { setup.shortFor.insert(id) }
            }
        }
        return setup
    }

    var islandOpensOnClick: Bool {
        get { store.string(forKey: Keys.islandOpensOnClick) == "true" }
        set { store.set(newValue ? "true" : "false", forKey: Keys.islandOpensOnClick) }
    }

    var islandOnEveryScreen: Bool {
        get { store.string(forKey: Keys.islandOnEveryScreen) == "true" }
        set { store.set(newValue ? "true" : "false", forKey: Keys.islandOnEveryScreen) }
    }

    var islandTellsNews: Bool {
        get { store.string(forKey: Keys.islandTellsNews) != "false" }
        set { store.set(newValue ? "true" : "false", forKey: Keys.islandTellsNews) }
    }

    private func json<T: Decodable>(_ key: String, as type: T.Type) -> T? {
        store.string(forKey: key).flatMap { try? JSONDecoder().decode(type, from: Data($0.utf8)) }
    }

    private func setJSON<T: Encodable>(_ value: T?, _ key: String) {
        guard let value else { return store.set(nil as String?, forKey: key) }
        guard let data = try? JSONEncoder().encode(value) else { return }
        store.set(String(decoding: data, as: UTF8.self), forKey: key)
    }

    // MARK: - Contas

    /// As contas acompanhadas, em JSON. Nada gravado (ou gravado corrompido/vazio) vale
    /// como uma conta legada por tipo — exatamente o app de antes das contas múltiplas.
    /// O e-mail mora aqui porque não é segredo (é rótulo); credencial NUNCA entra neste
    /// JSON, ela continua no Keychain sob o id da conta.
    ///
    /// Lido a CADA `displayName` (rótulo da conta), inclusive de dentro do scheduler fora
    /// da main thread — por isso o decode fica em cache, sob trava. A chave do cache é o
    /// texto gravado: ler a string do `UserDefaults` é barato, e assim uma escrita feita
    /// por outra instância do store (o app tem mais de uma) também invalida.
    var accounts: [AccountInstance] {
        get {
            let raw = store.string(forKey: Keys.accounts)
            accountsCacheLock.lock()
            defer { accountsCacheLock.unlock() }
            if let cached = accountsCache, cached.raw == raw { return cached.accounts }
            accountsDecodeCount += 1
            let decoded = raw.flatMap { try? JSONDecoder().decode([AccountInstance].self, from: Data($0.utf8)) }
            let removed = removedAccounts
            var accounts = (decoded?.isEmpty == false) ? decoded! : AccountsCatalog.defaultAccounts.filter { !removed.contains($0.id) }
            // Tipos novos presos à máquina precisam entrar em instalações que já tinham
            // `accounts` persistido. Só eles são mesclados: quem o dono removeu nunca pode
            // ressuscitar numa atualização.
            for defaultAccount in AccountsCatalog.defaultAccounts where defaultAccount.kind.legacyIsMachineBound && !removed.contains(defaultAccount.id) {
                guard !accounts.contains(where: { $0.id == defaultAccount.id }) else { continue }
                let defaultIndex = AccountsCatalog.defaultAccounts.firstIndex(where: { $0.id == defaultAccount.id }) ?? 0
                var insertion = accounts.endIndex
                for later in AccountsCatalog.defaultAccounts.dropFirst(defaultIndex + 1) {
                    if let index = accounts.firstIndex(where: { $0.id == later.id }) {
                        insertion = index
                        break
                    }
                }
                accounts.insert(defaultAccount, at: insertion)
            }
            accountsCache = (raw, accounts)
            return accounts
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            let raw = String(decoding: data, as: UTF8.self)
            store.set(raw, forKey: Keys.accounts)
            accountsCacheLock.lock()
            accountsCache = newValue.isEmpty ? nil : (raw, newValue)
            accountsCacheLock.unlock()
        }
    }

    /// As contas de sempre que a pessoa removeu. Grave antes de `accounts`: é a mudança dela que
    /// faz a lista ser lida de novo.
    var removedAccounts: Set<String> {
        get { json(Keys.removedAccounts, as: Set<String>.self) ?? [] }
        set { setJSON(newValue.isEmpty ? nil : newValue, Keys.removedAccounts) }
    }

    private let accountsCacheLock = NSLock()
    private var accountsCache: (raw: String?, accounts: [AccountInstance])?
    /// Quantas vezes o JSON foi decodificado — só para o teste do cache.
    private(set) var accountsDecodeCount = 0
}

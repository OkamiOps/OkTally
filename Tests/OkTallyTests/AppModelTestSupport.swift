import Foundation
@testable import OkTally

struct SilentNotifications: NotificationSending {
    func send(_ notice: Notice) async {}
}

extension UserDefaults {
    /// Preferências que só existem neste teste.
    static func forTest() -> UserDefaults { MemoryDefaults() }
}

/// Em memória, e não num domínio com nome sorteado: um domínio de verdade deixa um arquivo em
/// ~/Library/Preferences a cada rodada, e com nome fixo os testes em paralelo se atropelam.
private final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    private let lock = NSLock()

    init() { super.init(suiteName: nil)! }

    override func object(forKey key: String) -> Any? { lock.withLock { values[key] } }
    override func set(_ value: Any?, forKey key: String) { lock.withLock { values[key] = value } }
    override func removeObject(forKey key: String) { lock.withLock { values[key] = nil } }

    // Os acessos com tipo não são obrigados a passar pelos de cima.
    override func string(forKey key: String) -> String? { object(forKey: key) as? String }
    override func dictionary(forKey key: String) -> [String: Any]? { object(forKey: key) as? [String: Any] }
    override func array(forKey key: String) -> [Any]? { object(forKey: key) as? [Any] }
    override func data(forKey key: String) -> Data? { object(forKey: key) as? Data }
    override func bool(forKey key: String) -> Bool { object(forKey: key) as? Bool ?? false }
    override func integer(forKey key: String) -> Int { object(forKey: key) as? Int ?? 0 }
    override func double(forKey key: String) -> Double { object(forKey: key) as? Double ?? 0 }
    override func set(_ value: Bool, forKey key: String) { set(value as Any?, forKey: key) }
    override func set(_ value: Int, forKey key: String) { set(value as Any?, forKey: key) }
    override func set(_ value: Double, forKey key: String) { set(value as Any?, forKey: key) }
}

extension AppModel {
    /// Um modelo inteiro em memória, com os provedores que o teste quiser.
    @MainActor
    static func forTest(
        providers: [UsageProvider] = [],
        storage: StorageManaging? = nil,
        tokenHistory: TokenHistoryStoring? = nil,
        defaults: UserDefaults = .forTest()
    ) -> AppModel {
        let registry = PluginRegistry()
        providers.forEach(registry.register)
        let storage = storage ?? (try! SQLiteStorage(path: ":memory:"))
        let scheduler = Scheduler(registry: registry, storage: storage, alertEngine: AlertEngine(),
                                  alertDispatcher: AlertDispatcher(sender: SilentNotifications()))
        return AppModel(registry: registry, scheduler: scheduler, storage: storage, tokenHistory: tokenHistory,
                        defaults: defaults)
    }
}

/// Um login que nunca chega à rede.
struct NoOAuth: OAuthManaging {
    func validAccessToken(providerId: String, config: OAuthConfig) async throws -> String { throw URLError(.notConnectedToInternet) }
    func exchangeCode(_ code: String, verifier: String, config: OAuthConfig) async throws -> OAuthToken { throw URLError(.notConnectedToInternet) }
    func exchangeManualCode(code: String, state: String, verifier: String, config: OAuthConfig) async throws -> OAuthToken { throw URLError(.notConnectedToInternet) }
    func refresh(providerId: String, config: OAuthConfig) async throws -> OAuthToken { throw URLError(.notConnectedToInternet) }
}

final class FakeMiMoSession: MiMoSessionStoring {
    var isLoggedIn = false
}

extension AccountsCenter.Services {
    /// Nada daqui toca o Keychain, a rede ou o navegador.
    static func forTest(
        preferences: PreferencesStore = PreferencesStore(store: UserDefaults.forTest(), secretStore: FakeSecretStore()),
        tokens: TokenStoring = InMemoryTokenStore(),
        oauth: OAuthManaging = NoOAuth(),
        readyHere: Set<AccountKind> = []
    ) -> Self {
        .init(preferences: preferences, tokens: tokens, browser: BrowserOAuthFlow(manager: oauth), manual: ManualCodeOAuthFlow(manager: oauth),
              device: DeviceCodeFlow(tokenStore: tokens), mimo: FakeMiMoSession(), isReadyHere: { readyHere.contains($0) }, openURL: { _ in })
    }
}

extension TokenAnalytics {
    func tokens(onDay day: String) -> Int? { dailyBuckets.first { $0.day == day }?.tokens }
}

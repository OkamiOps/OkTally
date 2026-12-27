import Foundation
@testable import OkTally

struct SilentNotifications: NotificationSending {
    func send(title: String, body: String) async {}
}

extension UserDefaults {
    /// Um domínio só do teste, para não encostar nas preferências de quem roda a suíte.
    static func forTest() -> UserDefaults { UserDefaults(suiteName: "oktally.tests.\(UUID().uuidString)")! }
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

import UserNotifications

protocol NotificationSending {
    func send(_ notice: Notice) async
}

/// A Central de Notificações do macOS.
final class UNNotificationSender: NSObject, NotificationSending, UNUserNotificationCenterDelegate {
    private static let signIn = "signIn"
    private static let account = "account"

    /// Clicaram no aviso: em qual conta, e se é para entrar de novo.
    var onOpen: (@MainActor (_ accountId: String, _ signsIn: Bool) -> Void)?

    func requestAuthorizationIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([UNNotificationCategory(
            identifier: Self.signIn, actions: [UNNotificationAction(identifier: Self.signIn, title: L("Entrar de novo"), options: .foreground)], intentIdentifiers: []
        )])
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    func send(_ notice: Notice) async {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = .default
        content.userInfo = [Self.account: notice.accountId]
        if notice.kind == .signedOut { content.categoryIdentifier = Self.signIn }
        // O mesmo assunto da mesma conta substitui o anterior, em vez de empilhar.
        let identifier = [notice.accountId, notice.kind.rawValue, notice.window ?? ""].joined(separator: "\u{1}")
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }

    /// Com a janela do app na frente o macOS engoliria o aviso.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier != UNNotificationDismissActionIdentifier,
              let account = response.notification.request.content.userInfo[Self.account] as? String else { return }
        let signsIn = response.notification.request.content.categoryIdentifier == Self.signIn
        await onOpen?(account, signsIn)
    }
}

import Foundation

/// Por onde todo aviso passa: a Central de Notificações e, por alguns segundos, a ilha.
final class NoticeCenter: NotificationSending {
    private let system: NotificationSending
    /// Quem tem a ilha. Os avisos nascem antes do modelo existir.
    @MainActor weak var appModel: AppModel?

    init(system: NotificationSending) { self.system = system }

    func send(_ notice: Notice) async {
        await tellIsland(notice)
        await system.send(notice)
    }

    @MainActor
    private func tellIsland(_ notice: Notice) {
        guard let appModel, let news = appModel.news(for: notice) else { return }
        appModel.tellOnIsland(news)
    }
}

extension AppModel {
    /// O aviso como a ilha o mostra: o logo, quanto resta e poucas palavras.
    func news(for notice: Notice, now: Date = Date()) -> IslandNews? {
        guard let lane = lanes(now: now).first(where: { $0.id == notice.accountId }) else { return nil }
        let quota = notice.kind == .signedOut || notice.kind == .balance ? nil : lane.quota(notice.window) ?? lane.main
        return IslandNews(accountId: lane.id, mark: lane.mark, text: notice.short, isAlarm: notice.isAlarm,
                          reading: quota.map { GaugeReading($0.course.at(0)) }, left: quota.map { Int($0.course.left.rounded()) })
    }
}

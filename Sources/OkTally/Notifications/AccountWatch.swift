import Foundation

/// Percebe o que muda entre uma leitura e a outra: a cota que voltou, a que vai sobrar e o login que
/// caiu.
@MainActor
final class AccountWatch {
    private enum Keys {
        static let spare = "watch.spare"
        static let signedOut = "watch.signedOut"
    }

    /// Passado este tempo da renovação, "voltou" já não é notícia.
    private static let backIsNews: TimeInterval = 3600
    /// Vai sobrar: quanto, no mínimo, e a quantas horas de renovar.
    private static let spareAtLeast = 25.0
    private static let spareHours = 0.75...12.0
    /// Um tropeço da rede ou do provedor pode parecer um login caído; dois seguidos, não.
    private static let failuresBeforeTelling = 2

    private let sender: NotificationSending
    private let defaults: UserDefaults
    private let settings: AlertSettings
    /// Ler a conta agora, sem esperar a vez dela.
    private let read: (String) -> Void
    /// Quanto o provedor leva para mostrar a cota nova depois da hora marcada.
    private let grace: TimeInterval
    private var failures: [String: Int] = [:]
    private var alarms: [String: Task<Void, Never>] = [:]

    init(sender: NotificationSending, defaults: UserDefaults, settings: AlertSettings, grace: TimeInterval = 20, read: @escaping (String) -> Void) {
        self.sender = sender
        self.defaults = defaults
        self.settings = settings
        self.grace = grace
        self.read = read
    }

    /// Chegou uma leitura boa. `before` é a anterior.
    func saw(_ snapshot: ProviderSnapshot, before: ProviderSnapshot?, name: String, now: Date = Date()) async {
        let id = snapshot.providerId
        failures[id] = nil
        if told(Keys.signedOut).contains(id) { setTold(told(Keys.signedOut).filter { $0 != id }, Keys.signedOut) }
        waitForRenewal(of: snapshot, now: now)
        guard settings.allows(.back, id), let before else { return }
        for window in snapshot.quotas {
            guard let left = left(window), let was = before.quotas.first(where: { $0.label == window.label }), let wasLeft = self.left(was),
                  let renewed = was.shape.resetAt, renewed <= now, now.timeIntervalSince(renewed) <= Self.backIsNews,
                  wasLeft <= Double(settings.cuts.last), left >= 50 else { continue }
            await sender.send(NoticeWriter(moment: Moment(now: now)).back(id, name: name, window: window.label))
        }
    }

    /// A leitura falhou.
    func failed(_ id: String, _ kind: ProviderErrorPresentation, name: String, lastGood: Date?, now: Date = Date()) async {
        guard kind == .needsReauth else { return }
        failures[id, default: 0] += 1
        // O GrokBot cai junto com o Cursor dele, e o login é o mesmo. Quem nunca leu nada não caiu.
        guard failures[id, default: 0] >= Self.failuresBeforeTelling, settings.allows(.signedOut, id), lastGood != nil, AccountID.kind(of: id) != .grokbot,
              !told(Keys.signedOut).contains(id) else { return }
        setTold(told(Keys.signedOut) + [id], Keys.signedOut)
        await sender.send(NoticeWriter(moment: Moment(now: now)).signedOut(id, name: name, lastGood: lastGood))
    }

    /// A cota longa vai renovar daqui a pouco com muito por usar?
    func consider(_ lane: AccountLane, now: Date = Date()) async {
        guard settings.allows(.spare, lane.id), lane.isReliable, let quota = lane.long, let reset = quota.course.reset, quota.course.pace != nil,
              Self.spareHours.contains(reset), quota.course.spare >= Self.spareAtLeast else { return }
        let renewsAt = now.addingTimeInterval(reset * 3600), key = "\(lane.id)\u{1}\(quota.label)"
        var warned = (defaults.dictionary(forKey: Keys.spare) as? [String: Date] ?? [:]).filter { $0.value > now }
        if let last = warned[key], abs(last.timeIntervalSince(renewsAt)) < 3600 { return }
        warned[key] = renewsAt
        defaults.set(warned, forKey: Keys.spare)
        await sender.send(NoticeWriter(moment: Moment(now: now)).spare(lane.id, name: lane.name, window: quota.label, percent: Int(quota.course.spare.rounded()), renewsAt: renewsAt))
    }

    func forget(_ ids: Set<String>) {
        for id in ids {
            failures[id] = nil
            alarms.removeValue(forKey: id)?.cancel()
        }
        setTold(told(Keys.signedOut).filter { !ids.contains($0) }, Keys.signedOut)
    }

    /// Quem espera a sessão voltar quer saber na hora, e não na próxima volta do relógio.
    private func waitForRenewal(of snapshot: ProviderSnapshot, now: Date) {
        let id = snapshot.providerId
        alarms.removeValue(forKey: id)?.cancel()
        let next = snapshot.quotas.compactMap { window -> Date? in
            guard let left = left(window), left <= Double(settings.cuts.last), let reset = window.shape.resetAt, reset > now, reset.timeIntervalSince(now) < 24 * 3600 else { return nil }
            return reset
        }.min()
        guard let next, settings.allows(.back, id) else { return }
        let wait = next.timeIntervalSince(now) + grace
        alarms[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.read(id)
        }
    }

    private func left(_ window: QuotaWindow) -> Double? { window.shape.usedPercent.flatMap { $0.isFinite ? 100 - min(100, max(0, $0)) : nil } }
    private func told(_ key: String) -> [String] { defaults.array(forKey: key) as? [String] ?? [] }
    private func setTold(_ ids: [String], _ key: String) { defaults.set(ids, forKey: key) }
}

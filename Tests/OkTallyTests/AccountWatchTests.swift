import XCTest
@testable import OkTally

@MainActor
final class AccountWatchTests: XCTestCase {
    private let sender = FakeNotificationSender()
    private let defaults = UserDefaults.forTest()
    private lazy var settings = AlertSettings(preferences: PreferencesStore(store: defaults, secretStore: FakeSecretStore()))
    private var reads: [String] = []
    private lazy var watch = makeWatch()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws { AppLanguage.current = .portuguese }
    override func tearDown() async throws { AppLanguage.current = .automatic() }

    private func makeWatch() -> AccountWatch {
        AccountWatch(sender: sender, defaults: defaults, settings: settings, read: { [unowned self] in reads.append($0) })
    }

    /// `renews` em minutos a partir de agora.
    private func reading(_ left: Double, renews: Double, window: String = "5h", id: String = "claude") -> ProviderSnapshot {
        ProviderSnapshot(providerId: id, fetchedAt: now, quotas: [
            QuotaWindow(label: window, shape: .periodicCounter(used: 100 - left, limit: 100, resetAt: now.addingTimeInterval(renews * 60)))
        ], usageDetail: nil)
    }

    // MARK: - Voltou

    func test_back_onlyWhenItHadRunOut_andTheRenewalIsRecent() async {
        await watch.saw(reading(100, renews: 300), before: reading(0, renews: -2), name: "Claude", now: now)
        XCTAssertEqual(sender.notices.map(\.kind), [.back])

        await watch.saw(reading(100, renews: 300), before: reading(60, renews: -2), name: "Claude", now: now)
        await watch.saw(reading(100, renews: 300), before: reading(0, renews: -90), name: "Claude", now: now)
        await watch.saw(reading(4, renews: 100), before: reading(5, renews: 100), name: "Claude", now: now)
        await watch.saw(reading(100, renews: 300), before: nil, name: "Claude", now: now)
        XCTAssertEqual(sender.notices.count, 1)
    }

    func test_back_respectsTheSwitches() async {
        settings.toggleMute(.back, "claude")
        await watch.saw(reading(100, renews: 300), before: reading(0, renews: -2), name: "Claude", now: now)
        XCTAssertTrue(sender.notices.isEmpty)
        await watch.saw(reading(100, renews: 300, id: "codex"), before: reading(0, renews: -2, id: "codex"), name: "Codex", now: now)
        XCTAssertEqual(sender.notices.map(\.accountId), ["codex"])
    }

    /// Quem está sem cota é lido de novo assim que ela renova, e só quem está sem cota.
    func test_anEmptyQuota_isReadRightAfterItRenews() async throws {
        let watch = AccountWatch(sender: sender, defaults: defaults, settings: settings, grace: 0.02, read: { [unowned self] in reads.append($0) })
        await watch.saw(reading(0, renews: 0.0005, id: "claude"), before: nil, name: "Claude", now: now)
        await watch.saw(reading(60, renews: 0.0005, id: "codex"), before: nil, name: "Codex", now: now)
        await watch.saw(reading(0, renews: 0.0005, id: "kiro"), before: nil, name: "Kiro", now: now)
        watch.forget(["kiro"])
        XCTAssertTrue(reads.isEmpty)
        for _ in 0..<100 where reads.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(reads, ["claude"])
    }

    // MARK: - Login caiu

    func test_signedOut_isToldOnce_afterTwoFailures_evenAcrossRelaunches() async {
        await watch.failed("mimo", .needsReauth, name: "MiMo", lastGood: now, now: now)
        XCTAssertTrue(sender.notices.isEmpty, "um tropeço não é um login caído")
        await watch.failed("mimo", .needsReauth, name: "MiMo", lastGood: now, now: now)
        await watch.failed("mimo", .needsReauth, name: "MiMo", lastGood: now, now: now)
        XCTAssertEqual(sender.notices.map(\.kind), [.signedOut])

        let relaunched = makeWatch()
        for _ in 0..<3 { await relaunched.failed("mimo", .needsReauth, name: "MiMo", lastGood: now, now: now) }
        XCTAssertEqual(sender.notices.count, 1)

        await relaunched.saw(reading(50, renews: 300, id: "mimo"), before: nil, name: "MiMo", now: now)
        for _ in 0..<2 { await relaunched.failed("mimo", .needsReauth, name: "MiMo", lastGood: now, now: now) }
        XCTAssertEqual(sender.notices.count, 2, "entrou e caiu de novo")
    }

    func test_signedOut_ignoresOtherFailures_grokBot_andWhoNeverWorked() async {
        for _ in 0..<3 {
            await watch.failed("claude", .error, name: "Claude", lastGood: now, now: now)
            await watch.failed("cursor-grokbot", .needsReauth, name: "GrokBot", lastGood: now, now: now)
            await watch.failed("codex", .needsReauth, name: "Codex", lastGood: nil, now: now)
        }
        XCTAssertTrue(sender.notices.isEmpty)
    }

    // MARK: - Vai sobrar

    private func lane(left: Double, pace: Double?, reset: Double) -> AccountLane {
        AccountLane(id: "codex", name: "Codex", kind: .codex, long: Quota(label: "weekly", span: .week, course: QuotaCourse(left: left, pace: pace, reset: reset, cycle: 168)))
    }

    func test_spare_oncePerRenewal_inTheLastHours() async {
        await watch.consider(lane(left: 50, pace: 10, reset: 10), now: now)
        XCTAssertTrue(sender.notices.isEmpty, "nasce desligado")

        settings.toggle(.spare)
        await watch.consider(lane(left: 50, pace: 10, reset: 30), now: now)
        await watch.consider(lane(left: 20, pace: 10, reset: 10), now: now)
        await watch.consider(lane(left: 50, pace: nil, reset: 10), now: now)
        XCTAssertTrue(sender.notices.isEmpty)

        await watch.consider(lane(left: 50, pace: 10, reset: 10), now: now)
        await makeWatch().consider(lane(left: 49, pace: 10, reset: 9), now: now.addingTimeInterval(3600))
        XCTAssertEqual(sender.notices.map(\.kind), [.spare])
    }
}

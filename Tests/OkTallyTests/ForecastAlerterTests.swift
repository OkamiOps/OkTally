import XCTest
import OkTallyQuotas
@testable import OkTally

@MainActor
final class ForecastAlerterTests: XCTestCase {
    private final class Inbox: NotificationSending {
        private(set) var messages: [(title: String, body: String)] = []
        func send(title: String, body: String) async { messages.append((title, body)) }
    }

    private let defaults = UserDefaults.forTest()
    private let inbox = Inbox()
    private var isEnabled = true
    /// Segunda-feira, 28/12/2026, 12:00 no fuso de quem roda.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12))!

    override func setUp() { AppLanguage.current = .portuguese }
    override func tearDown() { AppLanguage.current = .automatic() }

    private func makeAlerter() -> ForecastAlerter {
        ForecastAlerter(sender: inbox, defaults: defaults, isEnabled: { [unowned self] in isEnabled })
    }

    private func forecast(used: Double = 66, endsIn hours: Double? = 20, renewsIn: Double = 100,
                          state: UsageForecastState = .slowDown, window: String = "weekly", readHoursAgo: Double = 0) -> UsageForecast {
        let ends = hours.map { now.addingTimeInterval($0 * 3600) }
        let renews = now.addingTimeInterval(renewsIn * 3600)
        return UsageForecast(id: ForecastWindowID(providerId: "claude", windowLabel: window), cadence: .weekly,
                             currentUsedPercent: used, samples: [UsageHistoryPoint(date: now.addingTimeInterval(-readHoursAgo * 3600), usedPercent: used)], ratePerDay: nil, safeRatePerDay: nil,
                             exhaustionAt: ends, resetAt: renews, gap: ends.map { renews.timeIntervalSince($0) }, state: state)
    }

    private func consider(_ forecast: UsageForecast, with alerter: ForecastAlerter? = nil, others: [QuotaReport.Account] = []) async {
        await (alerter ?? makeAlerter()).consider([forecast], accountName: "Claude Code",
                                                  report: { QuotaReport(generatedAt: self.now, accounts: others) }, now: now)
    }

    // MARK: - Quando

    func test_warnsWhenItEndsWithinADay_beforeRenewing() async {
        await consider(forecast())
        XCTAssertEqual(inbox.messages.count, 1)
    }

    func test_staysQuiet_whenThereIsNoProblemYet() async {
        await consider(forecast(endsIn: 30))
        await consider(forecast(used: 20), with: nil)
        await consider(forecast(endsIn: 20, state: .onPace))
        await consider(forecast(endsIn: nil, state: .noExhaustion))
        await consider(forecast(used: 100, endsIn: 0))
        XCTAssertEqual(inbox.messages.map(\.title), [])
    }

    /// O Mac acordou: a última leitura é de ontem, e a de agora ainda está chegando.
    func test_staysQuiet_untilThereIsAFreshReading() async {
        await consider(forecast(readHoursAgo: 8))
        XCTAssertTrue(inbox.messages.isEmpty)

        await consider(forecast())
        XCTAssertEqual(inbox.messages.count, 1)
    }

    func test_staysQuiet_whenTurnedOff_andWarnsOnceTurnedBackOn() async {
        isEnabled = false
        await consider(forecast())
        XCTAssertTrue(inbox.messages.isEmpty)

        isEnabled = true
        await consider(forecast())
        XCTAssertEqual(inbox.messages.count, 1)
    }

    // MARK: - Uma vez por renovação

    func test_oncePerRenewal_evenAfterRelaunch() async {
        await consider(forecast())
        // O provedor devolve a mesma renovação com segundos de diferença.
        await consider(forecast(endsIn: 10, renewsIn: 100.005))
        XCTAssertEqual(inbox.messages.count, 1)

        await consider(forecast(window: "weekly-opus"))
        XCTAssertEqual(inbox.messages.count, 2, "outra janela é outro assunto")

        await consider(forecast(renewsIn: 100 + 7 * 24))
        XCTAssertEqual(inbox.messages.count, 3, "a semana seguinte também")
    }

    // MARK: - O que diz

    func test_message_saysWhenItEnds_whenItRenews_andWhoHasQuota() async throws {
        func account(_ id: String, _ left: Double, runsOut: Bool = false) -> QuotaReport.Account {
            .init(id: id, name: id.capitalized, plan: nil,
                  windows: [.init(name: "Weekly", leftPercent: left, renewsAt: nil, runsOutAt: runsOut ? now : nil, isEstimate: false)],
                  balance: nil, updatedAt: now, problem: nil)
        }
        await consider(forecast(), others: [account("claude", 34), account("codex", 88), account("supergrok", 97),
                                            account("cursor", 60), account("kiro", 90, runsOut: true)])

        let message = try XCTUnwrap(inbox.messages.first)
        XCTAssertEqual(message.title, "Claude Code · Semanal acaba antes de renovar")
        XCTAssertEqual(message.body, "No ritmo das últimas 24 h, acaba amanhã às 08:00 e só renova sex., 1 de jan. às 16:00. Com mais sobra agora: Supergrok (97%), Codex (88%).")
    }

    func test_message_skipsTheSuggestion_whenNobodyHasQuota() async throws {
        await consider(forecast(endsIn: 5))
        XCTAssertEqual(try XCTUnwrap(inbox.messages.first).body,
                       "No ritmo das últimas 24 h, acaba hoje às 17:00 e só renova sex., 1 de jan. às 16:00.")
    }
}

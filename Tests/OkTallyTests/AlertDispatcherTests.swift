// Tests/OkTallyTests/AlertDispatcherTests.swift
import XCTest
@testable import OkTally

final class FakeNotificationSender: NotificationSending {
    private(set) var notices: [Notice] = []
    var sentMessages: [(title: String, body: String)] { notices.map { ($0.title, $0.body) } }
    func send(_ notice: Notice) async { notices.append(notice) }
}

final class AlertDispatcherTests: XCTestCase {
    override func setUp() { AppLanguage.current = .portuguese }
    override func tearDown() { AppLanguage.current = .automatic() }

    private func event(_ window: String, _ percent: Double, _ cut: Double = 0.7, id: String = "claude") -> AlertEvent {
        AlertEvent(providerId: id, providerDisplayName: "Claude Code", windowLabel: window, threshold: .percentage(cut), currentPercent: percent, currentRemaining: nil, resetAt: nil, isEstimated: false)
    }

    func test_oneNoticePerWindow_inTheScreensWords() async {
        let sender = FakeNotificationSender()
        await AlertDispatcher(sender: sender, name: { ["claude": "Claude"][$0] }).dispatch([event("5h", 71), event("weekly", 91), event("5h", 80, id: "outra")])
        XCTAssertEqual(sender.notices.map(\.title), ["Claude: restam 29% da sessão", "Claude: restam 9% da semana", "Claude Code: restam 20% da sessão"])
    }

    /// De 60% usado para 95% numa leitura só: os dois cortes passaram, mas o assunto é um.
    func test_crossingTwoCutsAtOnce_isOneNotice() async {
        let sender = FakeNotificationSender()
        await AlertDispatcher(sender: sender).dispatch([event("weekly", 95, 0.7), event("weekly", 95, 0.9)])
        XCTAssertEqual(sender.notices.count, 1)
        XCTAssertEqual(AlertDispatcher.gravest([event("weekly", 95, 0.7), event("weekly", 95, 0.9)]).first?.threshold, .percentage(0.9))
    }

    func test_dispatch_withNoEvents_sendsNothing() async {
        let sender = FakeNotificationSender()
        await AlertDispatcher(sender: sender).dispatch([])
        XCTAssertTrue(sender.notices.isEmpty)
    }

    func test_balance_keepsItsCurrency() async {
        let sender = FakeNotificationSender()
        await AlertDispatcher(sender: sender).dispatch([AlertEvent(providerId: "deepseek", providerDisplayName: "DeepSeek", windowLabel: "balance", threshold: .lowBalance(5),
                                                                   currentPercent: nil, currentRemaining: 4.2, resetAt: nil, isEstimated: false, currency: "CNY")])
        XCTAssertEqual(sender.notices.first?.title, "DeepSeek: saldo de CNY\u{a0}4,20")
        XCTAssertEqual(sender.notices.first?.body, "Ficou abaixo de CNY\u{a0}5.")
    }
}

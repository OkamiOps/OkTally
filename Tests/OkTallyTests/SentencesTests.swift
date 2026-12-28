import XCTest
@testable import OkTally

final class SentencesTests: XCTestCase {
    private func sentences(_ language: AppLanguage) -> Sentences {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 14, minute: 20))!
        return Sentences(Moment(now: now, language: language, calendar: calendar, is24Hour: true))
    }

    private var pt: Sentences { sentences(.portuguese) }
    private var en: Sentences { sentences(.english) }

    private func lane(_ name: String, left: Double, pace: Double?, reset: Double?, cycle: Double = 168) -> AccountLane {
        AccountLane(id: name, name: name, kind: nil, long: Quota(label: "weekly", span: .week, course: QuotaCourse(left: left, pace: pace, reset: reset, cycle: cycle)))
    }

    private var claude: AccountLane { lane("Claude", left: 47, pace: 34.4, reset: 41) }
    private var devin: AccountLane { lane("Devin", left: 52, pace: 31.2, reset: 81) }
    private var codex: AccountLane { lane("Codex", left: 86, pace: 9.1, reset: 126) }
    private var cursor: AccountLane { lane("Cursor", left: 26, pace: 36, reset: 15.4) }

    func testTheVerdict() {
        XCTAssertEqual(pt.verdict([codex]), "Tudo chega até a renovação.")
        XCTAssertEqual(pt.verdict([codex, claude]), "Claude acaba amanhã às 23h07.")
        XCTAssertEqual(pt.verdict([devin, codex, claude]), "Claude acaba amanhã, Devin na sexta.")
        XCTAssertEqual(pt.verdict([devin, claude, lane("Kiro", left: 5, pace: 30, reset: 90)]), "Kiro acaba hoje, e mais 2 antes de renovar.")
        XCTAssertEqual(en.verdict([devin, claude]), "Claude runs out tomorrow, Devin on Friday.")
        XCTAssertEqual(pt.verdict([lane("Claude", left: 0, pace: 30, reset: 41)]), "Claude acabou.")
        XCTAssertEqual(pt.verdict([]), "Lendo suas cotas…")
    }

    func testTheHeadline() {
        XCTAssertEqual(pt.headline([codex]), "Todas chegam até a renovação.")
        XCTAssertEqual(pt.headline([claude]), "Claude acaba antes de renovar.")
        XCTAssertEqual(pt.headline([devin, claude]), "Claude e Devin acabam antes de renovar.")
        XCTAssertEqual(en.headline([devin, claude]), "Claude and Devin run out before renewing.")
        let four = ["A", "B", "C", "D"].map { lane($0, left: 20, pace: 40, reset: 90) }
        XCTAssertEqual(pt.headline(four), "4 contas acabam antes de renovar.")
        XCTAssertEqual(pt.headline([claude, devin, codex], at: 60), "Sábado, 2h20: Devin sem cota.")
        XCTAssertEqual(pt.headline([codex], at: 4), "Hoje, 18h20: todas com cota.")
    }

    func testAboutOneAccount() {
        XCTAssertEqual(pt.about(claude), "Claude acaba amanhã às 23h07 e volta na sexta às 7h20.")
        XCTAssertEqual(pt.about(codex), "Codex: vão sobrar 38% quando renovar, na segunda.")
        XCTAssertEqual(pt.about(cursor), "Cursor chega justo até renovar, amanhã.")
        XCTAssertEqual(pt.about(lane("Novo", left: 82, pace: nil, reset: 90)), "Novo: restam 82%.")
        var out = claude; out.state = .signedOut(since: nil)
        XCTAssertEqual(en.about(out), "Claude asked you to sign in again.")
        var session = codex
        session.short = Quota(label: "5h", span: .session, course: QuotaCourse(left: 12, pace: 22.5 * 24, reset: 1.08, cycle: 5, tolerance: 1.0 / 6))
        XCTAssertEqual(pt.about(session), "Codex: a sessão acaba às 14h52 e volta às 15h25.")
    }

    func testStatus() {
        XCTAssertTrue(pt.status(claude) == ("acaba amanhã 23h", true))
        XCTAssertTrue(pt.status(codex) == ("sobram 38%", false))
        XCTAssertTrue(pt.status(cursor) == ("chega justo", false))
        XCTAssertTrue(pt.status(lane("Novo", left: 82, pace: nil, reset: 90)) == ("sem previsão ainda", false))
        XCTAssertTrue(pt.status(lane("Fim", left: 0, pace: 30, reset: 90)) == ("acabou", true))
    }

    /// Sem ritmo não se sabe o que vai sobrar: só o que resta.
    func testWhatTheChartWritesOnTheQuota() {
        XCTAssertEqual(pt.remainder(codex.main!.course), "sobram 38%")
        XCTAssertEqual(pt.remainder(lane("Novo", left: 82, pace: nil, reset: 90).main!.course), "restam 82%")
        XCTAssertEqual(en.remainder(lane("Novo", left: 82, pace: nil, reset: 90).main!.course), "82% left")
    }

    /// Uma leitura velha não promete nada.
    func testNothingIsSaidAboutAnAccountWithoutAReading() {
        var out = claude; out.state = .signedOut(since: nil)
        XCTAssertEqual(pt.headline([out, codex]), "Todas chegam até a renovação.")
        XCTAssertTrue(pt.status(out) == ("pediu login", true))
    }
}

final class SurfaceSetupTests: XCTestCase {
    private func lane(_ id: String, left: Double, pace: Double, reset: Double, short: Quota? = nil) -> AccountLane {
        AccountLane(id: id, name: id, kind: nil, long: Quota(label: "weekly", span: .week, course: QuotaCourse(left: left, pace: pace, reset: reset, cycle: 168)), short: short)
    }

    private var lanes: [AccountLane] {
        [lane("claude", left: 47, pace: 34.4, reset: 41), lane("codex", left: 86, pace: 9.1, reset: 126), lane("devin", left: 52, pace: 31.2, reset: 81)]
    }

    func testPicksFollowTheOrderOfTheApp() {
        let setup = SurfaceSetup(picks: ["devin", SurfaceSetup.worst, "claude"], look: .bars)
        XCTAssertEqual(setup.ordered(by: ["claude", "codex", "devin"]), ["claude", "devin", "auto"])
        XCTAssertEqual(setup.ordered(by: ["devin", "codex", "claude"]), ["devin", "claude", "auto"])
    }

    func testTheWorstIsTheOneLongestWithoutQuota() {
        XCTAssertEqual(SurfaceItem.worst(of: lanes)?.id, "devin")
        XCTAssertEqual(SurfaceItem.worst(of: [lanes[1], lane("cursor", left: 26, pace: 36, reset: 15.4)])?.id, "cursor", "ninguém acaba: quem tem menos sobra")
        var out = lanes[2]; out.state = .signedOut(since: nil)
        XCTAssertEqual(SurfaceItem.worst(of: [lanes[0], out])?.id, "claude")
    }

    func testTheWorstNeverRepeatsAnAccountThatIsAlreadyThere() {
        let items = SurfaceItem.resolve(SurfaceSetup(picks: ["devin", SurfaceSetup.worst], look: .bars), lanes: lanes, order: lanes.map(\.id))
        XCTAssertEqual(items.map(\.lane.id), ["devin", "claude"])
        XCTAssertEqual(items.map(\.id), ["devin", "auto"])
    }

    func testTheShortQuotaCanBeTheOneShown() {
        let session = Quota(label: "5h", span: .session, course: QuotaCourse(left: 12, pace: nil, reset: 1, cycle: 5))
        let account = lane("codex", left: 86, pace: 9.1, reset: 126, short: session)
        var setup = SurfaceSetup(picks: ["codex"], look: .bars)
        XCTAssertEqual(SurfaceItem.resolve(setup, lanes: [account], order: ["codex"]).first?.quota?.label, "weekly")
        setup.shortFor = ["codex"]
        let item = SurfaceItem.resolve(setup, lanes: [account], order: ["codex"]).first
        XCTAssertEqual(item?.quota?.label, "5h")
        XCTAssertEqual(item?.isShort, true)
    }

    func testOnlyFourFit() {
        var setup = SurfaceSetup(picks: ["a", "b", "c"], look: .bars)
        XCTAssertTrue(setup.toggle("d"))
        XCTAssertFalse(setup.toggle("e"))
        XCTAssertEqual(setup.picks, ["a", "b", "c", "d"])
        XCTAssertTrue(setup.toggle("b"))
        XCTAssertEqual(setup.picks, ["a", "c", "d"])
    }

    func testAnAccountThatWentAwayLeavesNoHole() {
        XCTAssertEqual(SurfaceItem.resolve(SurfaceSetup(picks: ["sumiu", "codex"], look: .bars), lanes: lanes, order: ["codex"]).map(\.lane.id), ["codex"])
    }
}

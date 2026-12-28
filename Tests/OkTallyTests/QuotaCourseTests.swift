import XCTest
@testable import OkTally

final class QuotaCourseTests: XCTestCase {
    /// As contas do desenho aprovado, numa quarta às 14h20.
    private let claude = QuotaCourse(left: 47, pace: 34.4, reset: 41, cycle: 168)
    private let codex = QuotaCourse(left: 86, pace: 9.1, reset: 126, cycle: 168)
    private let devin = QuotaCourse(left: 52, pace: 31.2, reset: 81, cycle: 168)
    private let kiro = QuotaCourse(left: 58, pace: 4.6, reset: 288, cycle: 720)

    func testWhatRunsOutBeforeRenewing() throws {
        XCTAssertEqual(try XCTUnwrap(claude.endsAt), 32.8, accuracy: 0.05)
        XCTAssertEqual(devin.gap, 41, accuracy: 0.05)
        XCTAssertNil(codex.endsAt)
        XCTAssertEqual(codex.spare, 38.2, accuracy: 0.05)
    }

    /// Acabar uma hora antes de renovar não é ficar sem cota.
    func testEndingRightBeforeTheRenewalCountsAsMakingIt() {
        XCTAssertNil(kiro.endsAt)
        let tight = QuotaCourse(left: 50, pace: 50, reset: 27, cycle: 168)
        XCTAssertNil(tight.endsAt)
        XCTAssertEqual(tight.at(0).miss, 0)
        XCTAssertEqual(tight.spare, 0)
        XCTAssertNotNil(QuotaCourse(left: 50, pace: 50, reset: 27, cycle: 168, tolerance: 1).endsAt)
    }

    func testTheBarSplitsWhatIsLeftIntoSpareAndStillToBeUsed() {
        let now = codex.at(0)
        XCTAssertEqual(now.left, 86)
        XCTAssertEqual(now.keep, 38.2, accuracy: 0.05)
        XCTAssertEqual(now.miss, 0)
        let short = devin.at(0)
        XCTAssertEqual(short.keep, 0)
        XCTAssertEqual(short.miss, 100 - 52, accuracy: 0.01, "o que falta não passa do topo da barra")
    }

    func testGoingForwardInTime() {
        XCTAssertEqual(devin.at(60).left, 0, "acabou na sexta")
        XCTAssertEqual(devin.at(81).left, 100, "renovou no sábado")
        XCTAssertEqual(codex.at(24).left, 86 - 9.1, accuracy: 0.01)
        // O que sobra na renovação não muda por adiantar o relógio.
        XCTAssertEqual(codex.at(24).keep, codex.at(0).keep, accuracy: 0.01)
    }

    func testTheNextCycleUsesTheGentlerPace() {
        // Em 127 h gastou 53: dez pontos por dia, e não os 34 do dia pesado de hoje.
        XCTAssertEqual(claude.usualPace, 53 / (127 / 24), accuracy: 0.01)
        XCTAssertEqual(claude.at(41 + 24).left, 100 - 53 / (127 / 24), accuracy: 0.01)
    }

    /// Uma hora de ciclo não faz média: o próximo segue o ritmo de agora.
    func testAFreshCycleDoesNotFlattenTheNextOne() {
        XCTAssertEqual(QuotaCourse(left: 100, pace: 6, reset: 166, cycle: 168).usualPace, 6)
    }

    func testWithoutAPaceNothingIsPredicted() {
        let new = QuotaCourse(left: 82, pace: nil, reset: 100, cycle: 168)
        XCTAssertNil(new.endsAt)
        XCTAssertEqual(new.at(0), .init(left: 82, keep: 82, miss: 0))
        XCTAssertEqual(new.at(50).left, 82)
    }

    func testAnIdleAccountKeepsEverything() {
        let idle = QuotaCourse(left: 100, pace: 0, reset: 160, cycle: 168)
        XCTAssertNil(idle.endsAt)
        XCTAssertEqual(idle.at(0).keep, 100)
        XCTAssertEqual(idle.at(200).left, 100)
    }

    func testAnEmptyQuota() {
        let empty = QuotaCourse(left: 0, pace: 20, reset: 30, cycle: 168)
        XCTAssertEqual(empty.endsAt, 0)
        XCTAssertEqual(empty.gap, 30)
        XCTAssertEqual(empty.at(0).left, 0)
        XCTAssertEqual(empty.at(0).miss, 25, accuracy: 0.01)
    }

    func testHowLongItLasts() {
        XCTAssertEqual(devin.lasts()?.runsOut, true)
        XCTAssertEqual(devin.lasts()?.until ?? 0, 40, accuracy: 0.01)
        XCTAssertEqual(codex.lasts()?.until, 126)
        XCTAssertEqual(devin.lasts(from: 50)?.until, 81, "já acabou: a próxima parada é a renovação")
        XCTAssertEqual(codex.lasts(from: 130)?.until, 126 + 168)
        XCTAssertNil(QuotaCourse(left: 60, pace: nil, reset: nil, cycle: 168).lasts())
    }

    func testWithoutARenewalDate() {
        let open = QuotaCourse(left: 60, pace: 10, reset: nil, cycle: 720)
        XCTAssertEqual(open.at(24).left, 50)
        XCTAssertEqual(open.spare, 60)
        XCTAssertNil(open.safePace)
    }
}

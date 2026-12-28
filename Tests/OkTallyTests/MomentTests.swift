import XCTest
@testable import OkTally

final class MomentTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return c
    }()

    /// Quarta, 25 de novembro de 2026, 14h20: a hora do desenho aprovado.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 14, minute: 20))! }
    private var pt: Moment { Moment(now: now, language: .portuguese, calendar: calendar, is24Hour: true) }
    private var en: Moment { Moment(now: now, language: .english, calendar: calendar, is24Hour: true) }
    private var enAMPM: Moment { Moment(now: now, language: .english, calendar: calendar, is24Hour: false) }
    private func at(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3600) }

    func testClock() {
        XCTAssertEqual(pt.clock(at(40)), "6h20")
        XCTAssertEqual(pt.clock(at(8 + 2.0 / 3)), "23h")
        XCTAssertEqual(en.clock(at(40)), "6:20")
        XCTAssertEqual(enAMPM.clock(at(40)), "6:20 AM")
        XCTAssertEqual(enAMPM.clock(at(8 + 2.0 / 3)), "11 PM")
        XCTAssertEqual(pt.hour(at(40)), "6h")
        XCTAssertEqual(en.hour(at(40)), "6:00")
    }

    func testDays() {
        XCTAssertEqual(pt.when(at(2)), "hoje 16h20")
        XCTAssertEqual(pt.when(at(32 + 2.0 / 3)), "amanhã 23h")
        XCTAssertEqual(pt.when(at(40)), "sex 6h20")
        XCTAssertEqual(en.when(at(40)), "Fri 6:20")
        XCTAssertEqual(pt.onAxis(at(32 + 2.0 / 3)), "qui 23h")
        XCTAssertEqual(pt.weekday(at(81)), "sáb")
        XCTAssertEqual(pt.weekday(at(40), long: true), "sexta")
    }

    func testBrief() {
        XCTAssertEqual(pt.brief(at(3)), "17h20")
        XCTAssertEqual(pt.brief(at(40)), "sex 6h")
        XCTAssertEqual(pt.brief(at(288)), "12 dias")
        XCTAssertEqual(en.brief(at(288)), "12 days")
        XCTAssertTrue(pt.stacked(at(288)) == ("em 12", "dias"))
        XCTAssertTrue(pt.stacked(at(32 + 2.0 / 3)) == ("qui", "23h"))
        XCTAssertTrue(pt.stacked(at(1)) == ("hoje", "15h"))
    }

    /// Numa quarta, "qua" parece hoje: na semana que vem já se conta em dias.
    func testAWeekdayIsOnlyUsedWhileItSaysWhichOne() {
        XCTAssertFalse(pt.isFar(at(6 * 24 + 9)), "terça às 23h20")
        XCTAssertTrue(pt.isFar(at(6 * 24 + 12)), "quarta às 2h20")
        XCTAssertTrue(pt.isFar(at(170)))
        XCTAssertEqual(pt.brief(at(6 * 24 + 20)), "7 dias")
        XCTAssertTrue(pt.stacked(at(6 * 24 + 20)) == ("em 7", "dias"))
        XCTAssertEqual(pt.inSentence(at(6 * 24 + 20)), "em 7 dias")
    }

    func testInsideASentence() {
        XCTAssertEqual(pt.inSentence(at(40)), "na sexta")
        XCTAssertEqual(pt.inSentence(at(81)), "no sábado")
        XCTAssertEqual(pt.inSentence(at(20)), "amanhã")
        XCTAssertEqual(en.inSentence(at(40)), "on Friday")
        XCTAssertEqual(en.inSentence(at(288)), "in 12 days")
        XCTAssertEqual(pt.partOfDay(at(40)), "de manhã")
        XCTAssertEqual(pt.at(at(10 + 2.0 / 3)), "à 1h")
        XCTAssertEqual(pt.at(at(1)), "às 15h20")
        XCTAssertEqual(pt.calendarDay(at(240)), "sáb, 5 de dez")
        XCTAssertEqual(en.calendarDay(at(240)), "Sat, Dec 5")
    }

    func testDurations() {
        XCTAssertEqual(pt.duration(41), "1\u{a0}dia e 17\u{a0}h")
        XCTAssertEqual(en.duration(41), "1\u{a0}day 17\u{a0}h")
        XCTAssertEqual(pt.duration(48), "2\u{a0}dias")
        XCTAssertEqual(pt.duration(5 + 8.0 / 60), "5\u{a0}h\u{a0}08")
        XCTAssertEqual(pt.duration(17.4), "17\u{a0}h")
        XCTAssertEqual(pt.duration(0.68), "41\u{a0}min")
        XCTAssertEqual(pt.duration(23.999), "24\u{a0}h")
        XCTAssertEqual(pt.duration(47.9), "2\u{a0}dias")
    }

    func testAgo() {
        XCTAssertEqual(pt.ago(at(-0.005)), "agora mesmo")
        XCTAssertEqual(pt.ago(at(-0.1)), "há 6\u{a0}min")
        XCTAssertEqual(en.ago(at(-3.2)), "3\u{a0}h ago")
        XCTAssertEqual(en.ago(at(-24 * 20)), "20\u{a0}days ago")
    }

    func testLists() {
        XCTAssertEqual(AppLanguage.portuguese.list(["A"]), "A")
        XCTAssertEqual(AppLanguage.portuguese.list(["A", "B"]), "A e B")
        XCTAssertEqual(AppLanguage.english.list(["A", "B", "C"]), "A, B and C")
        XCTAssertEqual(AppLanguage.portuguese.list([]), "")
    }
}

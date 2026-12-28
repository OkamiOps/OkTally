import XCTest
@testable import OkTally

final class UsageYearTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return c
    }()
    /// Quarta, 25 de novembro de 2026, 14h20.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 14, minute: 20))! }

    private func reading(_ id: String, _ days: [(String, Int)], cost: AnalyticsCostSummary? = nil) -> UsageYear.Reading {
        .init(id: id, name: id.capitalized, analytics: TokenAnalytics(dailyBuckets: days.map { DailyTokens(day: $0.0, tokens: $0.1) }), cost: cost)
    }

    private func year(_ readings: [UsageYear.Reading]) -> UsageYear { UsageYear(readings, now: now, calendar: calendar) }

    private func words(_ year: UsageYear, _ language: AppLanguage = .portuguese) -> UsageWords {
        UsageWords(moment: Moment(now: now, language: language, calendar: calendar, is24Hour: true), year: year)
    }

    func test_everyDayFallsInItsPlace_andTheOldOnesAreLeftOut() {
        let y = year([reading("claude", [("2026-11-25", 7), ("2026-11-24", 5), ("2025-11-26", 3), ("2025-11-25", 1000)])])
        XCTAssertEqual(y.days()[y.today], 7)
        XCTAssertEqual(y.days()[y.today - 1], 5)
        XCTAssertEqual(y.days()[0], 3)
        XCTAssertEqual(y.tokens(y.whole), 15)
        XCTAssertEqual(calendar.dateComponents([.month, .day], from: y.date(0)), DateComponents(month: 11, day: 26))
    }

    func test_aSourceWithoutUseThisYear_isNotASource() {
        let y = year([reading("claude", [("2026-11-25", 7)]), reading("devin", [("2024-01-01", 9)]), reading("cursor", [])])
        XCTAssertEqual(y.sources.map(\.id), ["claude"])
    }

    /// O horário de verão muda a duração de um dia, e não o lugar dele.
    func test_daylightSaving_doesNotShiftTheDays() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = berlin.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 0, minute: 30))!
        let days = ["2026-03-28", "2026-03-29", "2026-03-30", "2026-10-24", "2026-10-25", "2026-10-26", "2026-12-28"]
        let y = UsageYear([reading("claude", days.map { ($0, 1) })], now: now, calendar: berlin)
        XCTAssertEqual(y.tokens(y.whole), days.count)
        let found = y.days().indices.filter { y.days()[$0] > 0 }.map { berlin.dateComponents([.month, .day], from: y.date($0)) }
        XCTAssertEqual(found.map { "\($0.month!)-\($0.day!)" }, ["3-28", "3-29", "3-30", "10-24", "10-25", "10-26", "12-28"])
    }

    func test_columns_areDaysInAMonth_andWholeWeeksInTheLongPeriods() {
        let y = year([])
        XCTAssertEqual(y.columns(.month).count, 30)
        XCTAssertTrue(y.columns(.month).allSatisfy { $0.count == 1 })
        for (period, weeks) in [(UsageYear.Period.quarter, 13), (.year, 52)] {
            let columns = y.columns(period)
            XCTAssertEqual(columns.count, weeks)
            XCTAssertTrue(columns.allSatisfy { $0.count == 7 })
            XCTAssertEqual(columns.last?.upperBound, UsageYear.length)
            XCTAssertTrue(zip(columns, columns.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
        }
    }

    func test_calendar_startsOnSunday_andEveryCellLeadsBackToItsDay() {
        let y = year([])
        XCTAssertEqual(y.cell(y.today).row, 3, "quarta")
        XCTAssertLessThanOrEqual(y.weekCount, 53)
        for day in y.whole { XCTAssertEqual(y.day(column: y.cell(day).column, row: y.cell(day).row), day) }
        XCTAssertNil(y.day(column: 0, row: y.lead - 1))
        XCTAssertNil(y.day(column: y.weekCount - 1, row: 4), "quinta que vem")
    }

    func test_leader_isWhoUsedMostThatDay() {
        let y = year([reading("claude", [("2026-11-25", 7), ("2026-11-24", 1)]), reading("codex", [("2026-11-25", 9), ("2026-11-24", 1)])])
        XCTAssertEqual(y.leader(y.today)?.id, "codex")
        XCTAssertEqual(y.leader(y.today - 1)?.id, "claude", "empate fica com a primeira conta")
        XCTAssertNil(y.leader(y.today - 2))
    }

    func test_biggestDays_descend_andSkipDaysWithoutUse() {
        let y = year([reading("claude", [("2026-11-25", 7), ("2026-11-20", 30), ("2026-11-10", 9)]), reading("codex", [("2026-11-10", 40)])])
        XCTAssertEqual(y.biggest(5).map { y.days()[$0] }, [49, 30, 7])
        XCTAssertEqual(y.biggest(1, of: "claude").map { y.days(of: "claude")[$0] }, [30])
    }

    func test_streak_countsUntilYesterday_whenTodayHasNotStarted() {
        XCTAssertEqual(year([reading("a", [("2026-11-24", 1), ("2026-11-23", 1), ("2026-11-21", 1)])]).streak().now, 2)
        let y = year([reading("a", [("2026-11-25", 1), ("2026-11-24", 1), ("2026-11-10", 1), ("2026-11-09", 1), ("2026-11-08", 1)])])
        XCTAssertEqual(y.streak().now, 2)
        XCTAssertEqual(y.streak().record, 3)
        XCTAssertEqual(year([reading("a", [("2026-11-20", 1)])]).streak().now, 0)
    }

    func test_weekdays_areAverages_fromMonday() {
        // Duas quartas e uma terça nos últimos 14 dias.
        let y = year([reading("a", [("2026-11-25", 10), ("2026-11-18", 30), ("2026-11-24", 8)])])
        let week = y.weekdays(UsageYear.length - 14..<UsageYear.length)
        XCTAssertEqual(week[2], 20)
        XCTAssertEqual(week[1], 4)
        XCTAssertEqual(week[0], 0)
    }

    func test_models_joinVersionsOfTheSameFamily() {
        func detail(_ model: String, _ tokens: Int) -> UsageDetail { UsageDetail(modelId: model, promptTokens: tokens, completionTokens: 0) }
        let analytics = TokenAnalytics(dailyBuckets: [
            DailyTokens(day: "2026-11-25", tokens: 100, models: [detail("claude-opus-4-8", 50), detail("claude-opus-5-1", 20), detail("claude-haiku-4-5", 30)]),
            DailyTokens(day: "2026-06-01", tokens: 500, models: [detail("claude-sonnet-4-5", 500)])
        ])
        let y = year([.init(id: "claude", name: "Claude", analytics: analytics)])
        let month = y.models(UsageYear.length - 30..<UsageYear.length, of: "claude")
        XCTAssertEqual(month.map(\.name), ["Opus", "Haiku"])
        XCTAssertEqual(month.map(\.tokens), [70, 30])
        XCTAssertEqual(y.models(y.whole, of: "claude").first?.name, "Sonnet")
        XCTAssertTrue(y.models(y.whole, of: "codex").isEmpty)
    }

    // MARK: - Por escrito

    func test_numbers_areShort_andFollowTheLanguage() {
        let cases: [(Int, String, String)] = [
            (0, "0", "0"), (640, "640", "640"), (1_200, "1,2\u{a0}mil", "1.2K"), (812_300, "812\u{a0}mil", "812K"), (999_700, "1\u{a0}M", "1M"),
            (53_000_000, "53\u{a0}M", "53M"), (76_940_000, "76,9\u{a0}M", "76.9M"), (999_600_000, "1\u{a0}bi", "1B"), (80_900_000_000, "80,9\u{a0}bi", "80.9B")
        ]
        for (tokens, portuguese, english) in cases {
            XCTAssertEqual(TokenText.short(tokens, language: .portuguese), portuguese)
            XCTAssertEqual(TokenText.short(tokens, language: .english), english)
        }
        XCTAssertEqual(TokenText.long(1_900_000_000, language: .portuguese), "1,9 bilhão")
        XCTAssertEqual(TokenText.long(2_100_000_000, language: .portuguese), "2,1 bilhões")
        XCTAssertEqual(TokenText.long(151_000_000, language: .english), "151 million")
    }

    func test_title_saysHowMuchAndWhen() {
        let y = year([reading("claude", [("2026-11-25", 1)])]), pt = words(y), en = words(y, .english)
        XCTAssertEqual(pt.title(2_100_000_000, in: .month, focus: nil, solo: nil), "2,1 bilhões de tokens em 30 dias.")
        XCTAssertEqual(en.title(2_100_000_000, in: .month, focus: nil, solo: nil), "2.1 billion tokens in 30 days.")
        XCTAssertEqual(pt.title(812_000, in: .year, focus: nil, solo: nil), "812 mil tokens em 12 meses.")
        // 2 de novembro de 2026 foi uma segunda, 23 dias atrás.
        let monday = y.today - 23..<y.today - 22
        XCTAssertEqual(pt.title(151_000_000, in: .month, focus: monday, solo: nil), "151 milhões na segunda, 2 de novembro.")
        XCTAssertEqual(en.title(151_000_000, in: .month, focus: monday, solo: nil), "151 million on Monday, November 2.")
        XCTAssertEqual(pt.title(9, in: .month, focus: y.today - 4..<y.today - 3, solo: nil), "9 no sábado, 21 de novembro.")
        XCTAssertEqual(pt.title(1_000_000, in: .month, focus: y.today..<y.today + 1, solo: "Codex"), "Codex: 1 milhão hoje.")
        XCTAssertEqual(pt.title(0, in: .quarter, focus: nil, solo: "Devin"), "Devin: nada em 90 dias.")
        XCTAssertEqual(en.title(0, in: .month, focus: y.today - 1..<y.today, solo: nil), "No tokens yesterday.")
    }

    func test_weeks_nameTheirDays() {
        let y = year([]), pt = words(y), en = words(y, .english)
        let inside = y.today - 6..<y.today + 1, across = y.today - 27..<y.today - 20
        XCTAssertEqual(pt.label(inside), "19 a 25 nov")
        XCTAssertEqual(en.label(inside), "Nov 19–25")
        XCTAssertEqual(pt.label(across), "29 out a 4 nov")
        XCTAssertEqual(en.within(across), "in the week of Oct 29 – Nov 4")
    }

    func test_axis_isSparse_andNamesTheMonthWhenItChanges() {
        let y = year([]), pt = words(y)
        XCTAssertEqual(pt.axis(y.columns(.month), .month), [1: "28 out", 8: "4 nov", 15: "11", 22: "18", 29: "hoje"])
        XCTAssertEqual(pt.axis(y.columns(.quarter), .quarter)[12], "esta semana")
        let months = pt.axis(y.columns(.year), .year).sorted { $0.key < $1.key }.map(\.value)
        XCTAssertEqual(months, ["dez", "jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov"])
    }

    func test_story_joinsMonthsOfTheSameSource() {
        let y = year([
            reading("cursor", [("2026-05-10", 90), ("2026-06-10", 90), ("2026-07-10", 90)]),
            reading("codex", [("2026-07-11", 10), ("2026-08-10", 90)]),
            reading("claude", [("2026-08-11", 10), ("2026-09-10", 90), ("2026-10-10", 90), ("2026-11-10", 90)])
        ])
        XCTAssertEqual(words(y).story(y.whole), "Quem você mais usou: Cursor até julho, Codex em agosto, Claude desde setembro.")
        XCTAssertEqual(words(y, .english).story(y.whole), "Who you used most: Cursor until July, Codex in August, Claude since September.")
        XCTAssertEqual(words(y).story(UsageYear.length - 91..<UsageYear.length), "Quem você mais usou: Claude.")
        XCTAssertNil(words(year([])).story(y.whole))
    }

    func test_portraits_areSentences() {
        let y = year([reading("claude", [("2026-11-02", 151_000_000)])]), pt = words(y), en = words(y, .english)
        XCTAssertEqual(pt.biggestDay(y.biggest(1)[0], of: nil), "Seu maior dia foi 2 de novembro: 151 milhões.")
        XCTAssertEqual(en.biggestDay(y.biggest(1)[0], of: "Claude"), "Claude's biggest day was November 2: 151 million.")
        XCTAssertEqual(pt.strongest(3, of: nil), "Quinta é o seu dia mais forte.")
        XCTAssertEqual(pt.strongest(5, of: "Codex"), "Sábado é o dia mais forte do Codex.")
        XCTAssertEqual((0..<7).map { pt.weekdayName($0) }, ["seg", "ter", "qua", "qui", "sex", "sáb", "dom"])
        XCTAssertEqual(pt.rowName(1), "seg")
        XCTAssertEqual(pt.streak((94, 94)), "94 dias seguidos, o seu recorde")
        XCTAssertEqual(pt.streak((3, 94)), "3 dias seguidos")
        XCTAssertEqual(en.streak((0, 12)), "Record: 12 days in a row")
    }

    // MARK: - Os cinco maiores dias

    /// As barras começam no mesmo lugar, e nenhuma data encosta nelas.
    @MainActor
    func testTheDatesHaveRoom() {
        XCTAssertEqual(TopDay.dateWidth(["seg, 2 de nov"]), 84, "o lugar de sempre")
        let long = "dom, 30 de ago"
        XCTAssertGreaterThan(OkFont.width(of: long, 12.5), 84)
        XCTAssertEqual(TopDay.dateWidth(["seg, 2 de nov", long]), OkFont.width(of: long, 12.5))
    }
}

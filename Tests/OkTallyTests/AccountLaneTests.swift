import XCTest
@testable import OkTally

final class AccountLaneTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func window(_ label: String, used: Double, inHours reset: Double, cycle: Double, _ cadence: RenewalCadence? = nil) -> QuotaWindow {
        let end = now.addingTimeInterval(reset * 3600)
        return QuotaWindow(label: label, shape: .rollingWindow(used: used, limit: 100, windowStart: end.addingTimeInterval(-cycle * 3600), resetAt: end),
                           renewalCadence: cadence)
    }

    private func lane(_ id: String = "codex", _ quotas: [QuotaWindow], error: ProviderErrorPresentation? = nil, prefer: String? = nil,
                      read: Double = 0, forecast: @escaping (String) -> UsageForecast? = { _ in nil }) -> AccountLane? {
        AccountLane.build(id: id, name: "Codex",
                          snapshot: ProviderSnapshot(providerId: id, fetchedAt: now.addingTimeInterval(-read * 3600), quotas: quotas, usageDetail: nil),
                          errorKind: error, preferredLabel: prefer, forecast: forecast, trail: { _ in [] }, now: now)
    }

    func testTheWeekSpeaksForTheAccountAndTheSessionComesAlong() throws {
        let lane = try XCTUnwrap(lane("codex", [window("5h", used: 60, inHours: 2, cycle: 5), window("semanal", used: 14, inHours: 100, cycle: 168, .weekly)]))
        XCTAssertEqual(lane.main?.label, "semanal")
        XCTAssertEqual(lane.main?.course.left, 86)
        XCTAssertEqual(lane.short?.label, "5h")
        XCTAssertEqual(lane.short?.title, "5\u{a0}h")
        XCTAssertTrue(lane.others.isEmpty)
    }

    func testTheChosenQuotaBecomesTheMainOne() throws {
        let quotas = [window("5h", used: 60, inHours: 2, cycle: 5), window("semanal", used: 14, inHours: 100, cycle: 168, .weekly)]
        let lane = try XCTUnwrap(lane("codex", quotas, prefer: "5h"))
        XCTAssertEqual(lane.main?.label, "5h")
        XCTAssertEqual(lane.long?.label, "semanal", "a outra continua à mão")
        XCTAssertEqual(try XCTUnwrap(self.lane("codex", quotas, prefer: "sumiu")).main?.label, "semanal")
        XCTAssertEqual(lane.onHorizon.main?.label, "semanal", "numa régua de dias, a sessão não diz nada")
    }

    /// Um limite de um modelo só, no fim, não é a conta acabando.
    func testAModelLimitDoesNotSpeakForTheAccount() throws {
        let lane = try XCTUnwrap(lane("codex", [
            window("semanal", used: 20, inHours: 100, cycle: 168, .weekly),
            window("GPT-5.3-Codex-Spark (weekly)", used: 95, inHours: 100, cycle: 168, .weekly),
            window("weekly-opus", used: 90, inHours: 100, cycle: 168, .weekly)
        ]))
        XCTAssertEqual(lane.main?.label, "semanal")
        XCTAssertEqual(lane.others.map(\.label), ["GPT-5.3-Codex-Spark (weekly)", "weekly-opus"])
    }

    func testWhenEveryQuotaIsOfAModelTheTightestSpeaksAndItsSessionFollows() throws {
        let lane = try XCTUnwrap(lane("antigravity", [
            window("Gemini (5h)", used: 80, inHours: 2, cycle: 5), window("Gemini (weekly)", used: 10, inHours: 100, cycle: 168, .weekly),
            window("Claude/GPT (5h)", used: 5, inHours: 2, cycle: 5), window("Claude/GPT (weekly)", used: 40, inHours: 100, cycle: 168, .weekly)
        ]))
        XCTAssertEqual(lane.main?.label, "Claude/GPT (weekly)")
        XCTAssertEqual(lane.short?.label, "Claude/GPT (5h)")
    }

    func testASessionThatWillNotLast() throws {
        // Em 3 h gastou 80: faltam 20, que dão para 45 min, e ela só volta em 2 h.
        let tight = try XCTUnwrap(lane("codex", [window("5h", used: 80, inHours: 2, cycle: 5), window("semanal", used: 14, inHours: 100, cycle: 168, .weekly)]))
        XCTAssertTrue(tight.sessionRunsOut)
        XCTAssertFalse(tight.runsOut)
        XCTAssertEqual(tight.short?.course.endsAt ?? 0, 0.75, accuracy: 0.01)
        // Dez minutos de uso não viram um ritmo.
        let early = try XCTUnwrap(lane("codex", [window("5h", used: 12, inHours: 4.8, cycle: 5), window("semanal", used: 14, inHours: 100, cycle: 168, .weekly)]))
        XCTAssertNil(early.short?.course.pace)
        XCTAssertFalse(early.sessionRunsOut)
    }

    /// O app acabou de abrir e ainda não tem leituras: a cota já diz quanto se gastou desde que renovou.
    func testWithoutReadingsThePaceIsTheAverageOfTheCycle() throws {
        func course(_ quota: QuotaWindow, _ forecast: UsageForecast? = nil) throws -> QuotaCourse {
            try XCTUnwrap(lane("claude", [quota], forecast: { _ in forecast })?.main?.course)
        }
        let week = window("weekly", used: 30, inHours: 54, cycle: 168, .weekly)
        let average = try course(week)
        XCTAssertEqual(try XCTUnwrap(average.pace), 30.0 / 114 * 24, accuracy: 0.01)
        XCTAssertEqual(average.spare, 70 - 30.0 / 114 * 54, accuracy: 0.01)
        // Quando há leituras, vale o que elas medem, mesmo que seja nada.
        XCTAssertEqual(try course(week, measured(20)).pace, 20)
        XCTAssertEqual(try course(week, measured(0)).pace, 0)
        // Um dia ainda não é uma média.
        XCTAssertNil(try course(window("weekly", used: 9, inHours: 150, cycle: 168, .weekly)).pace)
        // Um número estimado não vira previsão.
        let guess = QuotaWindow(label: "weekly", shape: .estimated(used: 30, limit: 100, basis: .localTokenCount, resetAt: now.addingTimeInterval(54 * 3600)))
        XCTAssertNil(try course(guess).pace)
    }

    /// O desenho do que já foi começa na borda do gráfico.
    func testThePastReachesTheEdgeOfTheChart() throws {
        func quota(_ trail: [(Double, Double)], reset: Double = 54) throws -> Quota {
            let points = trail.map { UsageHistoryPoint(date: now.addingTimeInterval($0.0 * 3600), usedPercent: $0.1) }
            return try XCTUnwrap(AccountLane.quota(window("weekly", used: 30, inHours: reset, cycle: 168, .weekly), forecast: nil, trail: points, now: now))
        }
        func text(_ points: [Quota.TrailPoint]) -> String { points.map { "\(Int($0.hours.rounded())):\(Int($0.left.rounded()))" }.joined(separator: " ") }
        XCTAssertEqual(text(try quota([(-60, 20), (-20, 30)]).past(from: -30)), "-30:73 -20:70 0:70", "entre duas leituras, a linha que as une")
        XCTAssertEqual(text(try quota([(-10, 25)]).past(from: -57)), "-57:86 -10:75 0:70", "sem leitura antes: o ciclo começou cheio")
        XCTAssertEqual(text(try quota([]).past(from: -57)), "-57:85 0:70")
        XCTAssertEqual(text(try quota([], reset: 165).past(from: -57)), "-3:100 0:70", "renovou há três horas")
    }

    private func measured(_ pace: Double) -> UsageForecast {
        UsageForecast(id: ForecastWindowID(providerId: "claude", windowLabel: "weekly"), cadence: .weekly, currentUsedPercent: 30, samples: [], ratePerDay: pace,
                      safeRatePerDay: nil, exhaustionAt: nil, resetAt: nil, gap: nil, state: .onPace)
    }

    func testStates() throws {
        let week = [window("weekly", used: 30, inHours: 100, cycle: 168, .weekly)]
        XCTAssertNil(lane("claude", week, error: .notConfigured))
        XCTAssertEqual(try XCTUnwrap(lane("claude", week)).state, .fine)
        XCTAssertEqual(try XCTUnwrap(lane("claude", week, error: .error)).state, .fine, "uma leitura que falhou não apaga a de agora há pouco")
        let old = try XCTUnwrap(lane("claude", week, error: .error, read: 3))
        XCTAssertEqual(old.state, .stale(since: now.addingTimeInterval(-3 * 3600)))
        XCTAssertTrue(old.isReliable)
        let out = try XCTUnwrap(lane("claude", week, error: .needsReauth, read: 3))
        XCTAssertEqual(out.state, .signedOut(since: now.addingTimeInterval(-3 * 3600)))
        XCTAssertFalse(out.isReliable)
        XCTAssertEqual(try XCTUnwrap(lane("claude", [])).state, .silent)
        let first = AccountLane.build(id: "claude", name: "Claude", snapshot: nil, errorKind: nil, preferredLabel: nil, forecast: { _ in nil }, trail: { _ in [] }, now: now)
        XCTAssertEqual(first?.state, .waiting)
    }

    func testAQuotaThatRenewedSinceTheLastReading() throws {
        let lane = try XCTUnwrap(lane("claude", [window("5h", used: 90, inHours: -1, cycle: 5), window("weekly", used: 70, inHours: -2, cycle: 168, .weekly)], read: 3))
        XCTAssertEqual(lane.main?.course.left, 100)
        XCTAssertEqual(lane.main?.isAssumed, true)
        XCTAssertEqual(lane.main?.course.reset ?? 0, 166, accuracy: 0.01)
        XCTAssertNil(lane.short?.course.reset, "a sessão só volta a contar no próximo uso")
        XCTAssertFalse(lane.isReliable)
    }

    func testBalances() throws {
        let only = try XCTUnwrap(lane("openrouter", [QuotaWindow(label: "balance", shape: .creditBalance(remaining: 19.82, currency: "USD"))]))
        XCTAssertTrue(only.isBalanceOnly)
        XCTAssertNil(only.main)
        XCTAssertEqual(MoneyText.exact(19.82, language: .portuguese), "US$\u{a0}19,82")
        XCTAssertEqual(MoneyText.exact(19.82, language: .english), "$19.82")
        XCTAssertEqual(MoneyText.short(1217.4, language: .portuguese), "US$\u{a0}1.217")
        XCTAssertEqual(MoneyText.exact(5, "cny", language: .english), "CNY\u{a0}5.00")
        XCTAssertEqual(NumberText.percent(9.14, language: .portuguese), "9,1%")
        XCTAssertEqual(NumberText.percent(31.2, language: .portuguese), "31%")
    }

    // MARK: - Ordem

    private func bare(_ id: String, left: Double, pace: Double, reset: Double) -> AccountLane {
        AccountLane(id: id, name: id, kind: nil, long: Quota(label: "weekly", span: .week, course: QuotaCourse(left: left, pace: pace, reset: reset, cycle: 168)))
    }

    func testSorting() {
        let lanes = [bare("codex", left: 86, pace: 9.1, reset: 126), bare("claude", left: 47, pace: 34.4, reset: 41),
                     bare("cursor", left: 26, pace: 36, reset: 15.4), bare("devin", left: 52, pace: 31.2, reset: 81)]
        XCTAssertEqual(AccountSort.mine.sorted(lanes).map(\.id), ["codex", "claude", "cursor", "devin"])
        XCTAssertEqual(AccountSort.endsFirst.sorted(lanes).map(\.id), ["claude", "devin", "cursor", "codex"])
        XCTAssertEqual(AccountSort.leastLeft.sorted(lanes).map(\.id), ["cursor", "claude", "devin", "codex"])
        XCTAssertEqual(AccountSort.renewsFirst.sorted(lanes).map(\.id), ["cursor", "claude", "devin", "codex"])
    }

    func testAnAccountWithoutANumberGoesLast() {
        var out = bare("mimo", left: 1, pace: 50, reset: 90)
        out.state = .signedOut(since: nil)
        let lanes = [out, bare("codex", left: 86, pace: 9, reset: 126)]
        for sort in AccountSort.allCases where sort != .mine { XCTAssertEqual(sort.sorted(lanes).map(\.id), ["codex", "mimo"], sort.rawValue) }
    }

    func testReorderingWhatIsVisibleKeepsTheHiddenOnesInPlace() {
        XCTAssertEqual(AccountSort.seat(["c", "a", "d"], in: ["a", "x", "c", "d", "y"]), ["c", "x", "a", "d", "y"])
        XCTAssertEqual(AccountSort.seat([], in: ["a", "b"]), ["a", "b"])
    }
}

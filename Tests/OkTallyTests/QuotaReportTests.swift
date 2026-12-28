import XCTest
import OkTallyQuotas

final class QuotaReportTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_459_200)
    private func hours(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3600) }

    private func window(_ name: String, _ left: Double?, renews: Double? = nil, runsOut: Double? = nil,
                        estimate: Bool = false) -> QuotaReport.Window {
        .init(name: name, leftPercent: left, renewsAt: renews.map(hours), runsOutAt: runsOut.map(hours), isEstimate: estimate)
    }
    private func account(_ name: String, _ windows: [QuotaReport.Window] = [], balance: String? = nil,
                         updated: Double = 0, problem: String? = nil) -> QuotaReport.Account {
        .init(id: name.lowercased(), name: name, plan: nil, windows: windows, balance: balance,
              updatedAt: hours(updated), problem: problem)
    }

    // MARK: - Quanto sobra numa conta

    func test_left_isTheTightestWindowOfTheAccount() {
        XCTAssertEqual(account("Claude", [window("5h session", 62), window("Weekly", 41)]).leftPercent, 41)
        XCTAssertNil(account("OpenRouter", balance: "$3.00").leftPercent)
    }

    /// Com o grupo Claude/GPT zerado, o Antigravity ainda trabalha com o Gemini; e um limite
    /// de um modelo só não fecha o Codex.
    func test_left_ignoresLimitsThatOnlyCloseOneModel() {
        XCTAssertEqual(account("Antigravity", [
            window("Claude/GPT (5h session)", 100), window("Claude/GPT (Weekly)", 0),
            window("Gemini (5h session)", 90), window("Gemini (Weekly)", 70),
        ]).leftPercent, 70)
        XCTAssertEqual(account("Codex", [window("Weekly", 88), window("GPT-5.3-Codex-Spark (Weekly)", 0)]).leftPercent, 88)
    }

    // MARK: - A ordem

    func test_accounts_mostLeftFirst_thenBalances_thenNoData() {
        let report = QuotaReport(generatedAt: now, accounts: [
            account("MiMo", problem: "session expired"),
            account("OpenRouter", balance: "$3.00"),
            account("Claude", [window("Weekly", 41)]),
            account("Codex", [window("Weekly", 88)]),
        ])
        XCTAssertEqual(report.accounts.map(\.name), ["Codex", "Claude", "OpenRouter", "MiMo"])
    }

    // MARK: - O texto

    func test_text_saysWhoHasQuotaAndWhatIsAboutToEnd() {
        let report = QuotaReport(generatedAt: now, accounts: [
            account("Claude Code", [window("5h session", 62, renews: 2.2), window("Weekly", 41, renews: 27, runsOut: 14)]),
            account("Codex · ana", [window("Weekly", 88, renews: 121)]),
            account("OpenCode", [window("Weekly", 30, estimate: true)]),
            account("Cursor", [window("Cycle", 0, renews: 24 * 12)], updated: -5),
            account("OpenRouter", balance: "$12.40"),
            account("MiMo", problem: "session expired"),
        ])

        XCTAssertEqual(report.text(now: now.addingTimeInterval(12)), """
            AI subscription quotas from OkTally, updated 12s ago. Most left first.

               88%  Codex · ana  Weekly 88%, renews in 5d 1h
               41%  Claude Code  5h session 62%, renews in 2h 12m | Weekly 41%, renews in 1d 3h
                                 warning: Weekly runs out in about 14h at the current pace, before it renews
               30%  OpenCode     Weekly ~30%
                0%  Cursor       Cycle 0%, renews in 12d
                                 last read 5h ago
            $12.40  OpenRouter
                 -  MiMo         no data: session expired
            """)
    }

    func test_text_keepsWholeNicknames() {
        let report = QuotaReport(generatedAt: now, accounts: [
            account("Codex · 👩🏽‍💻 casa", [window("Weekly", 88)]), account("Claude", [window("Weekly", 41)]),
        ])
        XCTAssertTrue(report.text(now: now).contains("Codex · 👩🏽‍💻 casa  Weekly 88%"))
        XCTAssertTrue(report.text(now: now).contains("Claude          Weekly 41%"))
    }

    /// O arquivo fica no disco com o app fechado, e número velho com cara de novo engana.
    func test_text_warnsWhenTheAppStoppedWriting() {
        let report = QuotaReport(generatedAt: now, accounts: [account("Codex", [window("Weekly", 88)])])

        XCTAssertFalse(report.text(now: hours(0.25)).contains("closed"))
        XCTAssertTrue(report.text(now: hours(3)).hasPrefix(
            "OkTally looks closed: these numbers are 3h old."))
    }

    /// Lido horas depois, um "0%" que já renovou afastaria o agente de uma conta cheia.
    func test_windowsThatRenewedSinceTheReading_areUnknownNotEmpty() {
        let report = QuotaReport(generatedAt: now, accounts: [
            account("Claude", [window("5h session", 0, renews: 1), window("Weekly", 41, renews: 30)]),
            account("Codex", [window("Weekly", 0, renews: 2, runsOut: 1)]),
        ]).asOf(hours(3))

        XCTAssertEqual(report.accounts.map(\.leftPercent), [41, nil])
        XCTAssertTrue(report.text(now: hours(3)).contains("5h session renewed since the last reading | Weekly 41%"))
        XCTAssertFalse(report.text(now: hours(3)).contains("warning"))
    }

    // MARK: - O arquivo

    func test_file_roundTrips_andIgnoresFieldsFromNewerVersions() throws {
        let report = QuotaReport(generatedAt: now, accounts: [account("Codex", [window("Weekly", 88, renews: 5)])])
        let data = try report.encoded()
        XCTAssertEqual(try QuotaReport(data: data), report)

        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(json.contains("\"leftPercent\" : 88"))
        XCTAssertTrue(json.contains("2026-12-28T12:00:00Z"))
        let newer = json.replacingOccurrences(of: "\"accounts\"", with: "\"novidade\" : 1, \"accounts\"")
        XCTAssertEqual(try QuotaReport(data: Data(newer.utf8)), report)
    }
}

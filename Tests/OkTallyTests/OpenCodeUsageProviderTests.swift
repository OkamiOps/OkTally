// Tests/OkTallyTests/OpenCodeUsageProviderTests.swift
import XCTest
import GRDB
@testable import OkTally

/// Um `opencode.db` com as duas gerações de tabela, cortadas às colunas que o estimador lê.
/// O 2.x grava em `session_message` e, na atualização, copia para lá as mensagens do 1.x com
/// os mesmos ids; as antigas continuam em `message`. Conferido no banco real em 2026-12-28.
private struct OpenCodeFixture {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".db").path
    private let db: DatabaseQueue

    init(tables: Set<String> = ["message", "session_message"]) throws {
        db = try DatabaseQueue(path: path)
        try db.write { db in
            if tables.contains("message") {
                try db.execute(sql: "CREATE TABLE message (id text PRIMARY KEY, session_id text NOT NULL, time_created integer NOT NULL, data text NOT NULL)")
            }
            if tables.contains("session_message") {
                try db.execute(sql: "CREATE TABLE session_message (id text PRIMARY KEY, session_id text NOT NULL, type text NOT NULL, time_created integer NOT NULL, data text NOT NULL)")
            }
        }
    }

    func addV1(_ id: String, at date: Date, cost: Double = 0, input: Int = 0, output: Int = 0, reasoning: Int = 0,
               cacheRead: Int = 0, cacheWrite: Int = 0, model: String = "opencode/grok-4.5", role: String = "assistant") throws {
        let parts = model.split(separator: "/", maxSplits: 1)
        let data = """
        {"role":"\(role)","providerID":"\(parts[0])","modelID":"\(parts[1])","cost":\(cost),\(Self.tokens(input, output, reasoning, cacheRead, cacheWrite))}
        """
        try db.write {
            try $0.execute(sql: "INSERT INTO message VALUES (?, 's', ?, ?)", arguments: [id, Self.ms(date), data])
        }
    }

    func addV2(_ id: String, at date: Date, cost: Double = 0, input: Int = 0, output: Int = 0, reasoning: Int = 0,
               cacheRead: Int = 0, cacheWrite: Int = 0, model: String = "opencode/grok-4.5", type: String = "assistant") throws {
        let parts = model.split(separator: "/", maxSplits: 1)
        let data = type == "assistant" ? """
        {"model":{"providerID":"\(parts[0])","id":"\(parts[1])","variant":"default"},"cost":\(cost),\(Self.tokens(input, output, reasoning, cacheRead, cacheWrite))}
        """ : #"{"text":"oi"}"#
        try db.write {
            try $0.execute(sql: "INSERT INTO session_message VALUES (?, 's', ?, ?, ?)", arguments: [id, type, Self.ms(date), data])
        }
    }

    private static func ms(_ date: Date) -> Int64 { Int64(date.timeIntervalSince1970 * 1000) }
    private static func tokens(_ input: Int, _ output: Int, _ reasoning: Int, _ read: Int, _ write: Int) -> String {
        #""tokens":{"input":\#(input),"output":\#(output),"reasoning":\#(reasoning),"cache":{"read":\#(read),"write":\#(write)}}"#
    }
}

final class OpenCodeLocalEstimatorTests: XCTestCase {
    private let now = Date()
    private func hoursAgo(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

    // MARK: - Gasto

    func test_spent_sumsOnlyTheAnswersInsideTheWindow() throws {
        let db = try OpenCodeFixture()
        try db.addV1("a", at: hoursAgo(1), cost: 1.5)
        try db.addV1("b", at: hoursAgo(4), cost: 2.25)
        try db.addV1("fora", at: hoursAgo(10), cost: 100)

        XCTAssertEqual(OpenCodeLocalEstimator(dbPath: db.path).spentInCurrentWindow(windowHours: 5, now: now), Decimal(3.75))
    }

    func test_spent_countsWhatOpenCode2Writes_andEachAnswerOnce() throws {
        let db = try OpenCodeFixture()
        try db.addV1("migrada", at: hoursAgo(3), cost: 2)
        try db.addV2("migrada", at: hoursAgo(3), cost: 2)
        try db.addV2("nova", at: hoursAgo(1), cost: 5)
        try db.addV2("pergunta", at: hoursAgo(1), type: "user")

        XCTAssertEqual(OpenCodeLocalEstimator(dbPath: db.path).spentInCurrentWindow(windowHours: 5, now: now), Decimal(7))
    }

    /// O OpenCode também roda com a conta de outros provedores, e isso não gasta o plano dele.
    func test_spent_countsOnlyWhatOpenCodeItselfBills_whileTheTotalCountsAll() throws {
        let db = try OpenCodeFixture()
        try db.addV2("plano", at: hoursAgo(1), cost: 2, model: "opencode-go/kimi-k3.1")
        try db.addV1("avulso", at: hoursAgo(1), cost: 1, model: "opencode/big-pickle")
        try db.addV2("outra conta", at: hoursAgo(1), cost: 5, model: "alibaba/kimi-k3.1-pro")
        let estimator = OpenCodeLocalEstimator(dbPath: db.path)

        XCTAssertEqual(estimator.spentInCurrentWindow(windowHours: 5, now: now), Decimal(3))
        XCTAssertEqual(estimator.totalSpent(windowHours: 5, now: now), Decimal(8))
    }

    func test_spent_isZeroWhenNothingFallsInTheWindow() throws {
        let db = try OpenCodeFixture()
        try db.addV1("antiga", at: hoursAgo(30 * 24), cost: 5)

        XCTAssertEqual(OpenCodeLocalEstimator(dbPath: db.path).spentInCurrentWindow(windowHours: 5, now: now), Decimal(0))
    }

    func test_everyReading_isNilWithoutAReadableDatabase() throws {
        // "Não é um banco" cobre também o caso real: o arquivo travado pelo próprio OpenCode.
        let garbage = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".db").path
        try "isto não é um banco".write(toFile: garbage, atomically: true, encoding: .utf8)

        for path in ["/nonexistent/opencode.db", garbage, try OpenCodeFixture(tables: []).path] {
            let estimator = OpenCodeLocalEstimator(dbPath: path)
            XCTAssertNil(estimator.spentInCurrentWindow(windowHours: 5, now: now), path)
            XCTAssertNil(estimator.totalSpent(windowHours: 5, now: now), path)
            XCTAssertNil(estimator.modelTokens(windowHours: 5, now: now), path)
            XCTAssertNil(estimator.dailyTokens(windowDays: 7, now: now), path)
        }
    }

    func test_olderOpenCode_withoutTheNewTable_stillWorks() throws {
        let db = try OpenCodeFixture(tables: ["message"])
        try db.addV1("a", at: hoursAgo(1), cost: 1.5)

        XCTAssertEqual(OpenCodeLocalEstimator(dbPath: db.path).spentInCurrentWindow(windowHours: 5, now: now), Decimal(1.5))
    }

    // MARK: - Tokens

    func test_modelTokens_groupsByProviderAndModel() throws {
        let db = try OpenCodeFixture()
        try db.addV1("a", at: hoursAgo(1), input: 100, output: 40)
        try db.addV2("b", at: hoursAgo(1), input: 50, output: 10)
        try db.addV2("c", at: hoursAgo(1), input: 7, output: 3, model: "openrouter/openrouter/free")
        try db.addV2("fora", at: hoursAgo(10), input: 999, output: 999)

        let details = try XCTUnwrap(OpenCodeLocalEstimator(dbPath: db.path).modelTokens(windowHours: 5, now: now))

        let byModel = Dictionary(uniqueKeysWithValues: details.map { ($0.modelId, [$0.promptTokens, $0.completionTokens]) })
        XCTAssertEqual(byModel, ["opencode/grok-4.5": [150, 50], "openrouter/openrouter/free": [7, 3]])
    }

    /// O bug real: 56 milhões de tokens de 9 de julho apareciam em 29 de setembro, o dia em
    /// que a conversa foi retomada.
    func test_dailyTokens_goToTheDayOfEachAnswer() throws {
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: now)!
        let earlier = Calendar.current.date(byAdding: .day, value: -3, to: noon)!
        let db = try OpenCodeFixture()
        try db.addV2("comeco", at: earlier, input: 100, output: 20, reasoning: 1, cacheRead: 2, cacheWrite: 2)
        try db.addV2("retomada", at: noon, input: 5, output: 5)

        let buckets = try XCTUnwrap(OpenCodeLocalEstimator(dbPath: db.path).dailyTokens(windowDays: 7, now: now))

        XCTAssertEqual(buckets, [DailyTokens(day: TokenAnalytics.dayKey(earlier), tokens: 125),
                                 DailyTokens(day: TokenAnalytics.dayKey(noon), tokens: 10)])
    }
}

final class OpenCodeRateLimitParserTests: XCTestCase {
    func test_parse_extractsLimitNameAndRetryAfter_forGoUsageLimitError() throws {
        let body = Data("""
            {"_tag":"GoUsageLimitError","metadata":{"workspace":"ws_123","limitName":"weekly"}}
            """.utf8)

        let result = OpenCodeRateLimitParser.parse(statusCode: 429, body: body, retryAfterHeader: "120")

        XCTAssertEqual(result?.limitName, "weekly")
        let resetAt = try XCTUnwrap(result?.resetAt)
        XCTAssertEqual(resetAt.timeIntervalSinceNow, 120, accuracy: 2)
    }

    func test_parse_extractsLimitName_forFreeUsageLimitError() {
        let body = Data("""
            {"_tag":"FreeUsageLimitError","metadata":{"workspace":"ws_123","limitName":"5h"}}
            """.utf8)

        let result = OpenCodeRateLimitParser.parse(statusCode: 429, body: body, retryAfterHeader: nil)

        XCTAssertEqual(result?.limitName, "5h")
        XCTAssertNil(result?.resetAt)
    }

    func test_parse_nilForNon429Status() {
        let body = Data("""
            {"_tag":"GoUsageLimitError","metadata":{"limitName":"weekly"}}
            """.utf8)
        XCTAssertNil(OpenCodeRateLimitParser.parse(statusCode: 200, body: body, retryAfterHeader: "120"))
    }

    func test_parse_nilForUnrecognizedErrorTag() {
        let body = Data("""
            {"_tag":"SomeOtherError","metadata":{"limitName":"weekly"}}
            """.utf8)
        XCTAssertNil(OpenCodeRateLimitParser.parse(statusCode: 429, body: body, retryAfterHeader: nil))
    }

    func test_parse_nilForUnparseableBody() {
        let body = Data("not json".utf8)
        XCTAssertNil(OpenCodeRateLimitParser.parse(statusCode: 429, body: body, retryAfterHeader: nil))
    }
}

final class FakeOpenCodeLocalEstimating: OpenCodeLocalEstimating {
    var spentByWindowHours: [Int: Decimal] = [:]
    var modelTokensToReturn: [UsageDetail]?

    func spentInCurrentWindow(windowHours: Int, now: Date) -> Decimal? {
        return spentByWindowHours[windowHours]
    }

    func modelTokens(windowHours: Int, now: Date) -> [UsageDetail]? {
        return modelTokensToReturn
    }
}

final class OpenCodeUsageProviderTests: XCTestCase {
    private let budgets: [(label: String, hours: Int, budget: Decimal)] = [
        ("5h", 5, 12),
        ("weekly", 168, 30),
        ("monthly", 720, 60)
    ]

    func test_isAuthenticated_reflectsAPIKeyPresence() async {
        let provider = OpenCodeUsageProvider(apiKeyProvider: { "key" }, estimator: FakeOpenCodeLocalEstimating())
        let authenticated = await provider.isAuthenticated()
        XCTAssertTrue(authenticated)

        let unauthenticated = OpenCodeUsageProvider(apiKeyProvider: { nil }, estimator: FakeOpenCodeLocalEstimating())
        let notAuthenticated = await unauthenticated.isAuthenticated()
        XCTAssertFalse(notAuthenticated)
    }

    func test_fetchSnapshot_notDetected_whenNoAPIKey() async {
        let provider = OpenCodeUsageProvider(apiKeyProvider: { nil }, estimator: FakeOpenCodeLocalEstimating())
        do {
            _ = try await provider.fetchSnapshot()
            XCTFail("expected to throw")
        } catch OpenCodeError.notDetected {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func test_fetchSnapshot_notDetected_whenDBAbsent() async {
        let estimator = FakeOpenCodeLocalEstimating()
        // no entries -> nil for every window, simulating a missing DB
        let provider = OpenCodeUsageProvider(apiKeyProvider: { "key" }, estimator: estimator, goWindowBudgets: budgets)
        do {
            _ = try await provider.fetchSnapshot()
            XCTFail("expected to throw")
        } catch OpenCodeError.notDetected {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func test_fetchSnapshot_carriesModelTokensAsUsageDetail() async throws {
        let estimator = FakeOpenCodeLocalEstimating()
        estimator.spentByWindowHours = [5: 6, 168: 15, 720: 30]
        estimator.modelTokensToReturn = [
            UsageDetail(modelId: "xai/grok-4.5", promptTokens: 100, completionTokens: 50)
        ]
        let provider = OpenCodeUsageProvider(apiKeyProvider: { "key" }, estimator: estimator, goWindowBudgets: budgets)

        let snapshot = try await provider.fetchSnapshot()

        XCTAssertEqual(snapshot.usageDetail, [UsageDetail(modelId: "xai/grok-4.5", promptTokens: 100, completionTokens: 50)])
    }

    func test_fetchSnapshot_buildsThreeEstimatedWindows() async throws {
        let estimator = FakeOpenCodeLocalEstimating()
        estimator.spentByWindowHours = [5: 6, 168: 15, 720: 30]
        let provider = OpenCodeUsageProvider(apiKeyProvider: { "key" }, estimator: estimator, goWindowBudgets: budgets)

        let snapshot = try await provider.fetchSnapshot()

        XCTAssertEqual(snapshot.providerId, "opencode")
        XCTAssertEqual(snapshot.quotas.count, 3)

        let byLabel = Dictionary(uniqueKeysWithValues: snapshot.quotas.map { ($0.label, $0.shape) })

        guard case .estimated(let used5h, let limit5h, let basis5h, let reset5h) = byLabel["5h"] else {
            return XCTFail("expected estimated shape for 5h window")
        }
        XCTAssertEqual(used5h, 6)
        XCTAssertEqual(limit5h, 12)
        XCTAssertEqual(basis5h, .localTokenCount)
        XCTAssertNil(reset5h)
        XCTAssertEqual(byLabel["5h"]?.usedPercent, 50)

        guard case .estimated(let usedWeekly, let limitWeekly, _, _) = byLabel["weekly"] else {
            return XCTFail("expected estimated shape for weekly window")
        }
        XCTAssertEqual(usedWeekly, 15)
        XCTAssertEqual(limitWeekly, 30)
        XCTAssertEqual(byLabel["weekly"]?.usedPercent, 50)

        guard case .estimated(let usedMonthly, let limitMonthly, _, _) = byLabel["monthly"] else {
            return XCTFail("expected estimated shape for monthly window")
        }
        XCTAssertEqual(usedMonthly, 30)
        XCTAssertEqual(limitMonthly, 60)
        XCTAssertEqual(byLabel["monthly"]?.usedPercent, 50)
    }

    func test_fetchSnapshot_recordedRateLimit_overridesMatchingWindowOnly() async throws {
        let estimator = FakeOpenCodeLocalEstimating()
        estimator.spentByWindowHours = [5: 6, 168: 15, 720: 30]
        let provider = OpenCodeUsageProvider(apiKeyProvider: { "key" }, estimator: estimator, goWindowBudgets: budgets)

        let resetAt = Date().addingTimeInterval(3600)
        provider.recordRateLimit(limitName: "weekly", resetAt: resetAt)

        let snapshot = try await provider.fetchSnapshot()
        let byLabel = Dictionary(uniqueKeysWithValues: snapshot.quotas.map { ($0.label, $0.shape) })

        guard case .estimated(let used, let limit, let basis, let reset) = byLabel["weekly"] else {
            return XCTFail("expected estimated shape for weekly window")
        }
        XCTAssertEqual(used, 30)
        XCTAssertEqual(limit, 30)
        XCTAssertEqual(basis, .reactiveRateLimit)
        XCTAssertEqual(reset, resetAt)

        // Other windows remain untouched local estimates.
        guard case .estimated(_, _, let basis5h, _) = byLabel["5h"] else {
            return XCTFail("expected estimated shape for 5h window")
        }
        XCTAssertEqual(basis5h, .localTokenCount)
    }

    func test_fetchSnapshot_ignoresRateLimitOncePastResetTime() async throws {
        let estimator = FakeOpenCodeLocalEstimating()
        estimator.spentByWindowHours = [5: 6, 168: 15, 720: 30]
        let provider = OpenCodeUsageProvider(apiKeyProvider: { "key" }, estimator: estimator, goWindowBudgets: budgets)

        provider.recordRateLimit(limitName: "weekly", resetAt: Date().addingTimeInterval(-60))

        let snapshot = try await provider.fetchSnapshot()
        let byLabel = Dictionary(uniqueKeysWithValues: snapshot.quotas.map { ($0.label, $0.shape) })

        guard case .estimated(_, _, let basis, _) = byLabel["weekly"] else {
            return XCTFail("expected estimated shape for weekly window")
        }
        XCTAssertEqual(basis, .localTokenCount)
    }
}

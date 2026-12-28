import XCTest
@testable import OkTally

@MainActor
final class AppModelTokenHistoryTests: XCTestCase {
    private var history: TokenHistoryStore!
    private var model: AppModel!
    /// O que a fonte de tokens responde agora.
    private var source: TokenAnalytics?

    override func setUp() async throws {
        history = try TokenHistoryStore(path: ":memory:")
        let claude = FakeUsageProvider(id: "claude", displayName: "Claude Code")
        claude.isAuthenticatedResult = false
        model = AppModel.forTest(providers: [claude], tokenHistory: history)
        model.analyticsLoaders["claude"] = { [weak self] in await self?.source }
    }

    private func analytics(_ days: [String: Int]) -> TokenAnalytics {
        TokenAnalytics(cost: AnalyticsCostSummary(amountUSD: 3, kind: .metered, period: .last30Days), dailyBuckets: days.map { DailyTokens(day: $0.key, tokens: $0.value) })
    }

    func test_daysTheSourceForgot_stayOnScreen() async {
        source = analytics(["2026-11-01": 100, "2026-12-01": 50])
        await model.loadAnalyticsIfStale(providerId: "claude", maxAge: 0)

        source = analytics(["2026-12-01": 60])
        await model.loadAnalyticsIfStale(providerId: "claude", maxAge: 0)

        let shown = model.analyticsByProvider["claude"]
        XCTAssertEqual(shown?.dailyBuckets, [DailyTokens(day: "2026-11-01", tokens: 100), DailyTokens(day: "2026-12-01", tokens: 60)])
        XCTAssertEqual(shown?.cost?.amountUSD, 3, "o resto da leitura continua sendo o da fonte")
    }

    /// Ler os tokens leva alguns segundos, e o que já se sabia não precisa esperar por isso.
    func test_whatWasStored_isThereAsSoonAsTheAppOpens() throws {
        _ = try history.merge([DailyTokens(day: "2026-11-01", tokens: 100)], providerId: "claude")
        let reopened = AppModel.forTest(providers: [FakeUsageProvider(id: "claude", displayName: "Claude Code")], tokenHistory: history)
        XCTAssertEqual(reopened.analyticsByProvider["claude"]?.dailyBuckets, [DailyTokens(day: "2026-11-01", tokens: 100)])
    }

    func test_sourceThatDisappeared_stillShowsItsHistory() async throws {
        _ = try history.merge([DailyTokens(day: "2026-11-01", tokens: 100)], providerId: "claude")
        source = nil

        await model.loadAnalyticsIfStale(providerId: "claude", maxAge: 0)

        XCTAssertEqual(model.analyticsByProvider["claude"]?.dailyBuckets, [DailyTokens(day: "2026-11-01", tokens: 100)])
        XCTAssertFalse(model.analyticsUnavailableProviderIds.contains("claude"))
    }

    /// Com o menu fechado por um mês, ninguém lia os contadores e a fonte apagava os dela.
    func test_collectsWithoutAnyoneOpeningTheMenu() async throws {
        source = analytics(["2026-12-01": 50])

        model.start(collectTokensAfter: .zero)

        for _ in 0..<500 where model.analyticsByProvider.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(try history.merge([], providerId: "claude"), [DailyTokens(day: "2026-12-01", tokens: 50)])
    }

    func test_removingTheAccount_removesItsHistory_evenWithAReadingInFlight() async throws {
        source = analytics(["2026-12-01": 50])
        await model.loadAnalyticsIfStale(providerId: "claude", maxAge: 0)
        let release = AsyncStream<Void>.makeStream()
        model.analyticsLoaders["claude"] = { [weak self] in
            for await _ in release.stream { break }
            return await self?.source
        }
        let inFlight = Task { await model.loadAnalyticsIfStale(providerId: "claude", maxAge: 0) }
        for _ in 0..<200 where !model.analyticsLoadingProviderIds.contains("claude") { await Task.yield() }

        try model.removeAccount(id: "claude")
        release.continuation.yield()
        await inFlight.value

        XCTAssertEqual(try history.merge([], providerId: "claude"), [])
        XCTAssertNil(model.analyticsByProvider["claude"])
    }
}

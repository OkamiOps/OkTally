import XCTest
@testable import OkTally

private final class FakeHiggsfield: HiggsfieldFetching {
    var credits = 1071.25
    var pages: [HiggsfieldTransactionPage] = []
    private(set) var cursors: [Int?] = []

    func balance(accessToken: String) async throws -> HiggsfieldBalance {
        HiggsfieldBalance(credits: credits, subscription_plan_type: "plus")
    }

    func transactions(accessToken: String, cursor: Int?) async throws -> HiggsfieldTransactionPage {
        cursors.append(cursor)
        return pages[(cursor ?? 0) / 100]
    }
}

final class HiggsfieldUsageProviderTests: XCTestCase {
    private func tx(_ name: String, _ credits: Double, _ action: String, _ date: String) -> HiggsfieldTransaction {
        HiggsfieldTransaction(display_name: name, credits: credits, action: action, created_at: date)
    }

    private var december: HiggsfieldTransaction { tx("Subscription Credits", 1200, "grant", "2026-12-11T19:00:42.666103Z") }
    private var november: HiggsfieldTransaction { tx("Subscription Credits", 1200, "grant", "2026-11-11T19:00:36.808281Z") }

    private func makeProvider(_ client: FakeHiggsfield, extra: [String: String] = ["client_id": "cid"],
                              now: @escaping () -> Date = { HiggsfieldCycle.date("2026-12-28T12:00:00Z")! }) throws -> HiggsfieldUsageProvider {
        let store = InMemoryTokenStore()
        try store.save(OAuthToken(accessToken: "t", refreshToken: "r", expiresAt: nil, extra: extra), providerId: "higgsfield")
        return HiggsfieldUsageProvider(oauthManager: OAuthManager(store: store), tokenStore: store, client: client, now: now)
    }

    func test_snapshot_derivesTotalAndRenewalFromPlanRefill() async throws {
        let client = FakeHiggsfield()
        client.pages = [
            .init(items: [tx("Nano Banana 3", -0.75, "spend", "2026-12-28T12:27:17.106370Z")], next_cursor: 100),
            .init(items: [december, tx("Subscription Credits Reset", -1200, "deduct", "2026-12-11T19:00:42.648752Z"), november], next_cursor: 200)
        ]
        let snapshot = try await makeProvider(client).fetchSnapshot()
        XCTAssertEqual(snapshot.planLabel, "Plus")
        let window = try XCTUnwrap(snapshot.quotas.first)
        XCTAssertEqual(window.label, "monthly")
        XCTAssertEqual(window.renewalCadence, .monthly)
        XCTAssertEqual(try XCTUnwrap(window.shape.usedPercent), 128.75 / 12, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(window.shape.resetAt).timeIntervalSince(HiggsfieldCycle.date("2027-01-10T19:00:42Z")!), 0, accuracy: 1)
        XCTAssertEqual(client.cursors, [nil, 100])
    }

    func test_cycleIsCached_untilBalanceOutgrowsIt() async throws {
        let client = FakeHiggsfield()
        client.pages = [.init(items: [december, november], next_cursor: nil)]
        let provider = try makeProvider(client)
        _ = try await provider.fetchSnapshot()
        _ = try await provider.fetchSnapshot()
        XCTAssertEqual(client.cursors.count, 1)
        client.credits = 1500
        let window = try await provider.fetchSnapshot().quotas.first
        XCTAssertEqual(client.cursors.count, 2)
        XCTAssertEqual(window?.shape.usedPercent, 0)
    }

    func test_topUpAfterRefill_raisesTheTotal_butRefundsDoNot() {
        let cycle = HiggsfieldCycle(transactions: [
            tx("Credit Pack", 500, "grant", "2026-12-20T00:00:00Z"),
            tx("Seedance", 30, "refund", "2026-12-19T00:00:00Z"),
            december, tx("Credit Pack", 900, "grant", "2026-12-01T00:00:00Z"), november
        ])
        XCTAssertEqual(cycle?.limit, 1700)
    }

    func test_calendarMonthCycle_keepsTheDayOfMonth() {
        let next = HiggsfieldCycle.nextReset(after: HiggsfieldCycle.date("2026-08-14T00:00:00Z")!,
                                             previous: HiggsfieldCycle.date("2026-07-14T00:00:00Z")!)
        XCTAssertEqual(next, HiggsfieldCycle.date("2026-09-14T00:00:00Z"))
    }

    func test_accountWithoutPlanRefill_showsOnlyTheBalance() async throws {
        let client = FakeHiggsfield()
        client.pages = [.init(items: [], next_cursor: nil)]
        let snapshot = try await makeProvider(client).fetchSnapshot()
        XCTAssertEqual(snapshot.quotas, [QuotaWindow(label: "balance", shape: .creditBalance(remaining: Decimal(1071.25), currency: "credits"))])
    }

    func test_tokenWithoutClientId_asksForLogin() async throws {
        let provider = try makeProvider(FakeHiggsfield(), extra: [:])
        do {
            _ = try await provider.fetchSnapshot()
            XCTFail("expected failure")
        } catch { XCTAssertEqual(ProviderErrorPresentation.classify(error), .needsReauth) }
    }
}

final class HiggsfieldMCPClientTests: XCTestCase {
    private func makeClient() -> HiggsfieldMCPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        return HiggsfieldMCPClient(session: URLSession(configuration: config))
    }

    override func tearDown() {
        URLProtocolStub.stubQueues = [:]
        URLProtocolStub.stubResponses = [:]
        super.tearDown()
    }

    func test_balance_opensSessionAndReadsServerSentEvents() async throws {
        let sse = "event: message\r\ndata: {\"jsonrpc\":\"2.0\",\"method\":\"notifications/message\"}\r\n\r\nevent: message\r\ndata: {\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"{\\\"credits\\\":1071.25,\\\"subscription_plan_type\\\":\\\"plus\\\"}\"}]}}\r\n\r\n"
        URLProtocolStub.stubQueues[HiggsfieldMCPClient.endpoint] = [
            (Data(#"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-06-18"}}"#.utf8), 200),
            (Data(), 202),
            (Data(sse.utf8), 200)
        ]
        let balance = try await makeClient().balance(accessToken: "tok")
        XCTAssertEqual(balance, HiggsfieldBalance(credits: 1071.25, subscription_plan_type: "plus"))
        XCTAssertEqual(URLProtocolStub.lastAuthorization(for: HiggsfieldMCPClient.endpoint), "Bearer tok")
    }

    func test_structuredContent_winsOverProse() throws {
        let data = Data(#"{"jsonrpc":"2.0","id":2,"result":{"content":[{"type":"text","text":"You have credits"}],"structuredContent":{"credits":10,"subscription_plan_type":null}}}"#.utf8)
        let balance: HiggsfieldBalance = try HiggsfieldMCPClient.decodeToolResult(data, id: 2)
        XCTAssertEqual(balance.credits, 10)
    }

    func test_toolError_throws() {
        let data = Data(#"{"jsonrpc":"2.0","id":2,"result":{"isError":true,"content":[{"type":"text","text":"{\"credits\":0}"}]}}"#.utf8)
        XCTAssertThrowsError(try { let _: HiggsfieldBalance = try HiggsfieldMCPClient.decodeToolResult(data, id: 2) }())
    }

    func test_unauthorized_asksForLogin() async {
        URLProtocolStub.stubResponses[HiggsfieldMCPClient.endpoint] = (Data(), 401)
        do {
            _ = try await makeClient().balance(accessToken: "tok")
            XCTFail("expected failure")
        } catch { XCTAssertEqual(ProviderErrorPresentation.classify(error), .needsReauth) }
    }

    func test_oauth_sendsResourceAndKeepsClientIdForRefresh() {
        let config = HiggsfieldOAuth.config(instanceId: "higgsfield#abc123", clientId: "cid")
        let url = BrowserOAuthFlow.authorizeURL(config: config, redirect: config.redirectURI, challenge: "c", state: "s")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(items.contains(URLQueryItem(name: "resource", value: "https://mcp.higgsfield.ai/mcp")))
        XCTAssertEqual(BrowserOAuthFlow.redirectConfig(from: config, redirect: "x").resource, HiggsfieldOAuth.resource)
        let token = HiggsfieldOAuth.attaching(clientId: "cid", to: OAuthToken(accessToken: "a", refreshToken: "r", expiresAt: nil, extra: ["email": "e"]))
        XCTAssertEqual(token.extra, ["email": "e", "client_id": "cid"])
    }
}

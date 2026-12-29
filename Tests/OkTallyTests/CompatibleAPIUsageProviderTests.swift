import XCTest
@testable import OkTally

final class CompatibleAPIUsageProviderTests: XCTestCase {
    private let catalog = Data(#"{"object":"list","data":[{"id":"m"}]}"#.utf8)

    override func tearDown() {
        URLProtocolStub.stubResponses = [:]
        URLProtocolStub.resetRequestCounts()
        super.tearDown()
    }

    private func provider(_ address: String) -> CompatibleAPIUsageProvider {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        return CompatibleAPIUsageProvider(apiKeyProvider: { address + "\nk" }, session: URLSession(configuration: config))
    }

    private func stub(_ url: String, _ body: Data, _ status: Int = 200) { URLProtocolStub.stubResponses[URL(string: url)!] = (body, status) }

    func test_address_isCleanedAndNeverTravelsInTheOpen() {
        XCTAssertEqual(CompatibleAPIUsageProvider.baseURL("https://a.com/v1/")?.absoluteString, "https://a.com/v1")
        XCTAssertEqual(CompatibleAPIUsageProvider.baseURL("https://a.com/v1/chat/completions?x=1")?.absoluteString, "https://a.com/v1")
        XCTAssertNotNil(CompatibleAPIUsageProvider.baseURL("http://localhost:4000"))
        for bad in ["http://a.com/v1", "a.com", "ftp://a.com", "https://u:p@a.com"] { XCTAssertNil(CompatibleAPIUsageProvider.baseURL(bad), bad) }
    }

    func test_openAI_withoutBilling_onlyValidates() async throws {
        stub("https://a.com/v1/models", catalog)
        let result = try await provider("https://a.com/v1").fetchSnapshot()
        XCTAssertTrue(result.quotas.isEmpty)
        XCTAssertTrue(try XCTUnwrap(result.connectionNote).contains("OpenAI"))
    }

    /// O da Alibaba: sem catálogo, e um pedido vazio com chave boa é recusado pelo conteúdo.
    func test_anthropic_withoutCatalog_isRecognizedByAnEmptyRequest() async throws {
        stub("https://a.com/apps/anthropic/v1/models", Data(), 404)
        stub("https://a.com/apps/anthropic/v1/messages", Data(#"{"type":"error"}"#.utf8), 400)
        let result = try await provider("https://a.com/apps/anthropic").fetchSnapshot()
        XCTAssertTrue(try XCTUnwrap(result.connectionNote).contains("Anthropic"))
        XCTAssertEqual(URLProtocolStub.lastBody(for: URL(string: "https://a.com/apps/anthropic/v1/messages")!), "{}")
    }

    func test_rejectedKey_isSaidSo() async {
        stub("https://a.com/v1/models", Data("{}".utf8), 401)
        do {
            _ = try await provider("https://a.com/v1").fetchSnapshot()
            XCTFail("esperava recusa")
        } catch ProviderAPIError.rejectedCredential {} catch { XCTFail("\(error)") }
    }

    func test_liteLLM_budgetBecomesAQuota() async throws {
        stub("https://a.com/v1/models", catalog)
        stub("https://a.com/models", Data(), 404)
        stub("https://a.com/key/info", Data(#"{"info":{"spend":5,"max_budget":20,"budget_reset_at":"2027-01-01T00:00:00.123456+00:00"}}"#.utf8))
        let result = try await provider("https://a.com").fetchSnapshot()
        let shape = try XCTUnwrap(result.quotas.first?.shape)
        XCTAssertEqual(shape.usedPercent, 25)
        XCTAssertEqual(try XCTUnwrap(shape.resetAt).timeIntervalSince1970, 1_798_761_600, accuracy: 1)
        XCTAssertNil(CompatibleAPIUsageProvider.liteLLMQuota(Data(#"{"info":{"spend":5,"max_budget":null}}"#.utf8)))
    }

    func test_oneAPI_usageIsInCents_andUnlimitedIsNotAQuota() throws {
        let usage = Data(#"{"total_usage":250}"#.utf8)
        let quota = CompatibleAPIUsageProvider.oneAPIQuota(subscription: Data(#"{"hard_limit_usd":10,"access_until":0}"#.utf8), usage: usage)
        XCTAssertEqual(quota?.shape, .allotment(used: 2.5, limit: 10, expiresAt: nil))
        XCTAssertNil(CompatibleAPIUsageProvider.oneAPIQuota(subscription: Data(#"{"hard_limit_usd":100000000}"#.utf8), usage: usage))
    }
}

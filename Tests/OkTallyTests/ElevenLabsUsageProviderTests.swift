import XCTest
@testable import OkTally

final class ElevenLabsUsageProviderTests: XCTestCase {
    private func snapshot(_ json: String) throws -> ProviderSnapshot {
        try ElevenLabsUsageProvider.snapshot(data: Data(json.utf8), instanceId: "elevenlabs#abc123")
    }

    func test_monthlyPlan_mapsUsageResetAndCadence() throws {
        let result = try snapshot(#"{"tier":"growing_business","character_count":25000,"character_limit":100000,"next_character_count_reset_unix":1800000000,"character_refresh_period":"monthly_period"}"#)
        XCTAssertEqual(result.providerId, "elevenlabs#abc123")
        XCTAssertEqual(result.planLabel, "Growing Business")
        XCTAssertEqual(result.quotas, [QuotaWindow(
            label: "monthly",
            shape: .periodicCounter(used: 25000, limit: 100000, resetAt: Date(timeIntervalSince1970: 1_800_000_000)),
            renewalCadence: .monthly
        )])
    }

    func test_longerRefreshPeriod_isNotForecastAsMonthly() throws {
        let window = try XCTUnwrap(snapshot(#"{"tier":"pro","character_count":1,"character_limit":10,"next_character_count_reset_unix":1800000000,"character_refresh_period":"annual_period"}"#).quotas.first)
        XCTAssertEqual(window.label, "credits")
        XCTAssertNil(window.renewalCadence)
    }

    func test_missingReset_doesNotInventADate() throws {
        let window = try XCTUnwrap(snapshot(#"{"tier":"free","character_count":5,"character_limit":10,"next_character_count_reset_unix":null}"#).quotas.first)
        XCTAssertNil(window.shape.resetAt)
        XCTAssertEqual(window.shape.usedPercent, 50)
    }

    func test_malformedResponse_throws() {
        XCTAssertThrowsError(try snapshot("{}"))
        XCTAssertThrowsError(try snapshot(#"{"character_count":0,"character_limit":0}"#))
    }

    func test_unauthorized_distinguishesRestrictedKeyFromInvalidKey() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        defer { URLProtocolStub.stubResponses = [:] }
        let provider = ElevenLabsUsageProvider(apiKeyProvider: { "k" }, session: URLSession(configuration: config))
        for (status, restricted) in [("missing_permissions", true), ("invalid_api_key", false)] {
            URLProtocolStub.stubResponses[ElevenLabsUsageProvider.subscriptionURL] =
                (Data("{\"detail\":{\"status\":\"\(status)\",\"message\":\"x\"}}".utf8), 401)
            do {
                _ = try await provider.fetchSnapshot()
                XCTFail("expected failure")
            } catch ProviderAPIError.missingPermission {
                XCTAssertTrue(restricted)
            } catch ProviderAPIError.rejectedCredential {
                XCTAssertFalse(restricted)
            } catch { XCTFail("\(error)") }
        }
    }
}

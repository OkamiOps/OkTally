// Tests/OkTallyTests/CodexAnalyticsTests.swift
import XCTest
@testable import OkTally

final class CodexAnalyticsTests: XCTestCase {
    func test_parse_snakeCaseWithBucketArray() throws {
        let json = """
        {
            "stats": {
                "lifetime_tokens": 2200000000,
                "peak_daily_tokens": 385400000,
                "current_streak_days": 6,
                "longest_streak_days": 8,
                "longest_running_turn_sec": 2673,
                "daily_usage_buckets": [
                    {"date": "2026-08-10", "tokens": 1000},
                    {"date": "2026-08-11", "tokens": 79900000}
                ]
            }
        }
        """
        let analytics = try XCTUnwrap(TokenAnalytics(codexProfileJSON: Data(json.utf8)))

        XCTAssertEqual(analytics.dailyBuckets, [
            DailyTokens(day: "2026-08-10", tokens: 1000),
            DailyTokens(day: "2026-08-11", tokens: 79_900_000),
        ])
    }

    func test_parse_bucketDictionary_andInputOutputFallback() throws {
        let json = """
        {
            "stats": {
                "dailyUsageBuckets": {
                    "2026-08-09T00:00:00Z": {"input_tokens": 600, "output_tokens": 400}
                }
            }
        }
        """
        let analytics = try XCTUnwrap(TokenAnalytics(codexProfileJSON: Data(json.utf8)))
        XCTAssertEqual(analytics.dailyBuckets, [DailyTokens(day: "2026-08-09", tokens: 1000)])
    }

    func test_parse_missingStats_returnsNil() {
        XCTAssertNil(TokenAnalytics(codexProfileJSON: Data("{}".utf8)))
        XCTAssertNil(TokenAnalytics(codexProfileJSON: Data(#"{"stats": {}}"#.utf8)))
    }

    /// Uma conta sem uso respondeu; não é o mesmo que não ter resposta.
    func test_parse_withoutBuckets_isAnAccountWithoutUse() throws {
        let analytics = try XCTUnwrap(TokenAnalytics(codexProfileJSON: Data(#"{"stats": {"lifetime_tokens": 0}}"#.utf8)))
        XCTAssertEqual(analytics.dailyBuckets, [])
    }
}

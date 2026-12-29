import XCTest
@testable import OkTally

final class AlibabaCloudUsageProviderTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_500_000) // 2026-12-28

    private func snapshot(_ json: String, status: Int = 200) throws -> ProviderSnapshot {
        try AlibabaCloudUsageProvider.snapshot(data: Data(json.utf8), status: status, instanceId: "alibaba", now: now)
    }

    private func coupon(_ nominal: String, _ balance: String, expiry: String = "2027-06-01T00:00Z", status: String = "AVAILABLE", currency: String = "USD") -> String {
        "{\"Amount\":\"\(nominal)\",\"RemainAmount\":\"\(balance)\",\"Currency\":\"\(currency)\",\"StartTime\":\"2026-12-01T00:00Z\",\"EndTime\":\"\(expiry)\",\"Status\":\"\(status)\",\"CouponId\":1}"
    }

    private func reply(_ coupons: String...) -> String {
        "{\"TotalCount\":\(coupons.count),\"PageSize\":100,\"CurrentPage\":1,\"Data\":[\(coupons.joined(separator: ","))]}"
    }

    /// O exemplo de assinatura da própria documentação da Alibaba.
    func test_signature_matchesTheDocumentedExample() throws {
        let url = AlibabaCloudUsageProvider.signedURL(
            action: "DescribeRegions", version: "2014-05-26", parameters: [:], format: "XML",
            key: TwoPartKey(first: "testid", second: "testsecret"), nonce: "3ee8c1b8-83d3-44af-a94f-4e0ad82fd6cf",
            now: try XCTUnwrap(ISO8601DateFormatter().date(from: "2016-02-23T12:46:24Z")), endpoint: URL(string: "https://ecs.aliyuncs.com/")!)
        XCTAssertTrue(url.absoluteString.hasSuffix("&Signature=OLeaidS1JvxuMvnyHOwuJ%2BuX5qY%3D"), url.absoluteString)
        XCTAssertFalse(url.absoluteString.contains("testsecret"))
    }

    func test_coupon_showsShareLeftAndBalanceWithoutPromisingARenewal() throws {
        let result = try snapshot(reply(coupon("200", "161.920681555")))
        let quota = try XCTUnwrap(result.quotas.first)
        XCTAssertEqual(try XCTUnwrap(quota.shape.usedPercent), 19.0396592, accuracy: 0.0001)
        XCTAssertNil(quota.shape.resetAt)
        XCTAssertEqual(result.quotas.last?.shape, .creditBalance(remaining: Decimal(string: "161.920681555")!, currency: "USD"))
        XCTAssertNotNil(result.connectionNote)

        let lane = try XCTUnwrap(AccountLane.build(id: "alibaba", name: "Alibaba Cloud", snapshot: result, errorKind: nil, preferredLabel: nil,
                                                   forecast: { _ in nil }, trail: { _ in [] }, now: now))
        XCTAssertEqual(lane.main?.course.left.wholeLeft, 81)
        XCTAssertNil(lane.main?.course.endsAt)
        XCTAssertNotNil(lane.balance)
    }

    func test_expiredCancelledAndSpentCouponsDoNotCount() throws {
        let result = try snapshot(reply(coupon("500", "500", expiry: "2026-12-01T00:00Z"), coupon("500", "500", status: "CANCELLED"),
                                        coupon("50", "0"), coupon("1,000.00", "750.00")))
        XCTAssertEqual(result.quotas.first?.shape.usedPercent, 25)
        XCTAssertEqual(try snapshot(reply(coupon("50", "0"))).quotas.first?.shape.usedPercent, 100)
    }

    func test_expiryWithoutSeconds_isRead_andCurrenciesAreNotAdded() throws {
        let result = try snapshot(reply(coupon("200", "159.5", expiry: "2027-01-06T08:00Z"), coupon("700", "700", currency: "CNY")))
        XCTAssertEqual(result.quotas.first?.shape, .allotment(used: 40.5, limit: 200, expiresAt: ISO8601DateFormatter().date(from: "2027-01-06T08:00:00Z")))
        XCTAssertEqual(result.quotas.last?.shape, .creditBalance(remaining: Decimal(string: "159.5")!, currency: "USD"))
    }

    func test_noCoupon_isConnectedWithoutAQuota() throws {
        let result = try snapshot(reply())
        XCTAssertTrue(result.quotas.isEmpty)
        XCTAssertNotNil(result.connectionNote)
    }

    func test_errors_sayWhatToFix() {
        XCTAssertThrowsError(try snapshot(#"{"Code":"InvalidAccessKeyId.NotFound"}"#, status: 404)) {
            guard case ProviderAPIError.rejectedCredential = $0 else { return XCTFail("\($0)") }
        }
        XCTAssertThrowsError(try snapshot(#"{"Code":"NotAuthorized","Success":false}"#, status: 200)) {
            guard case ProviderAPIError.missingPermission(_, "bss:DescribeCoupon") = $0 else { return XCTFail("\($0)") }
        }
        XCTAssertThrowsError(try snapshot("{}"))
        XCTAssertThrowsError(try snapshot("oi", status: 502))
    }

    func test_networkPolicyAndUnknownRefusals_sayTheReason() {
        for body in [#"{"Code":"InvalidAccessKeyId.AccessPolicyDenied"}"#,
                     #"{"Code":"InvalidParameter","Message":"The specified parameter \"AccessKeyId.AccessPolicyDenied\" is not valid."}"#,
                     #"{"Code":"X","Message":"code: 400, Specified access key denied due to access policy."}"#] {
            XCTAssertThrowsError(try snapshot(body, status: 400)) {
                guard case ProviderAPIError.blockedNetwork = $0 else { return XCTFail("\($0)") }
            }
        }
        // Num erro, `Data` pode vir em qualquer forma.
        XCTAssertThrowsError(try snapshot(#"{"Code":"NotApplicable","Data":""}"#, status: 400)) {
            guard case ProviderAPIError.refused(_, "NotApplicable") = $0 else { return XCTFail("\($0)") }
        }
    }

    func test_allotment_survivesBeingStored() throws {
        for expiry in [now, nil] {
            let shape = QuotaShape.allotment(used: 1, limit: 4, expiresAt: expiry)
            XCTAssertEqual(try JSONDecoder().decode(QuotaShape.self, from: JSONEncoder().encode(shape)), shape)
        }
    }

    func test_whatIsLeftOnlyReadsFullOrEmptyWhenItIs() {
        XCTAssertEqual([100, 99.8941, 99.4, 50.5, 0.3, 0].map(\.wholeLeft), [100, 99, 99, 51, 1, 0])
    }
}

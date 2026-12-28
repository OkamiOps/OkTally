import XCTest
@testable import OkTally

final class UsagePaceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func window(_ used: Double, reset: Double, cycle: Double = 168) -> QuotaWindow {
        let end = now.addingTimeInterval(reset * 3600)
        return QuotaWindow(label: "weekly", shape: .rollingWindow(used: used, limit: 100, windowStart: end.addingTimeInterval(-cycle * 3600), resetAt: end), renewalCadence: .weekly)
    }

    /// Leituras em (horas a partir de agora, quanto usou, horas até renovar a partir de agora).
    private func usual(_ readings: [(Double, Double, Double)]) -> Double? {
        let history = readings.map { hours, used, reset in
            ProviderSnapshot(providerId: "claude", fetchedAt: now.addingTimeInterval(hours * 3600), quotas: [window(used, reset: reset)], usageDetail: nil)
        }
        let last = readings.last!
        return UsagePace.usual(window(last.1, reset: last.2), history: history, now: now)
    }

    func testItIsTheAverageOfTheLastCycleAcrossARenewal() throws {
        // Meio ponto por hora; renovou há 48 h, quando a anterior estava em 60.
        let before = stride(from: -168.0, to: -48, by: 3).map { ($0, 0.5 * ($0 + 168), -48.0) }
        let after = stride(from: -48.0, through: 0, by: 3).map { ($0, 0.5 * ($0 + 48), 120.0) }
        XCTAssertEqual(try XCTUnwrap(usual(before + after)), 12, accuracy: 0.3)
    }

    /// O app ficou fechado quatro dias e a cota renovou nesse meio-tempo.
    func testAGapCountsWhatWasUsedSinceTheRenewal() throws {
        XCTAssertEqual(try XCTUnwrap(usual([(-120, 28, -114), (-2, 29, 54), (0, 30, 54)])), 30.0 / 120 * 24, accuracy: 0.01)
    }

    func testAQuotaRenewedBeforeItsDateStartsFromZero() throws {
        XCTAssertEqual(try XCTUnwrap(usual([(-72, 40, 10), (-48, 90, 10), (-24, 6, 144), (0, 18, 144)])), (50.0 + 6 + 12) / 3, accuracy: 0.01)
    }

    func testAReadingThatWobblesIsNotUse() throws {
        XCTAssertEqual(try XCTUnwrap(usual([(-48, 10, 50), (-24, 9.6, 50), (0, 10, 50)])), 0.4 / 2, accuracy: 0.01)
    }

    func testAnUnusedQuotaIsNotUsed() {
        XCTAssertEqual(usual([(-96, 0, 72), (-48, 0, 120), (0, 0, 168)]), 0, "sem uso, a renovação anda junto com o relógio")
    }

    func testWithoutADayOfReadingsItIsTheAverageOfThisCycle() throws {
        XCTAssertEqual(try XCTUnwrap(usual([(-2, 29, 54), (0, 30, 54)])), 30.0 / 114 * 24, accuracy: 0.01)
        XCTAssertNil(usual([(-2, 1, 160), (0, 2, 160)]), "um ciclo que mal começou não tem média")
    }

    func testReadingsOlderThanACycleDoNotCount() throws {
        XCTAssertEqual(try XCTUnwrap(usual([(-600, 0, -500), (-200, 90, -190), (-48, 10, 100), (0, 14, 100)])), 2, accuracy: 0.01)
    }
}

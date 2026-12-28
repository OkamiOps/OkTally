// Tests/OkTallyTests/SQLiteStorageTests.swift
import XCTest
@testable import OkTally

final class SQLiteStorageTests: XCTestCase {
    func test_save_and_latestSnapshot_roundTrips() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        let older = ProviderSnapshot(
            providerId: "claude",
            fetchedAt: Date(timeIntervalSince1970: 1000),
            quotas: [QuotaWindow(label: "5h", shape: .rollingWindow(used: 10, limit: 100, windowStart: Date(timeIntervalSince1970: 0), resetAt: Date(timeIntervalSince1970: 2000)))],
            usageDetail: nil
        )
        let newer = ProviderSnapshot(
            providerId: "claude",
            fetchedAt: Date(timeIntervalSince1970: 2000),
            quotas: [QuotaWindow(label: "5h", shape: .rollingWindow(used: 20, limit: 100, windowStart: Date(timeIntervalSince1970: 0), resetAt: Date(timeIntervalSince1970: 2000)))],
            usageDetail: nil
        )

        try storage.save(older)
        try storage.save(newer)

        let latest = try storage.latestSnapshot(providerId: "claude")
        XCTAssertEqual(latest, newer)
    }

    func test_latestSnapshot_forUnknownProvider_returnsNil() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        XCTAssertNil(try storage.latestSnapshot(providerId: "nope"))
    }

    func test_snapshots_since_returnsAscendingSubset() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        let t0 = ProviderSnapshot(providerId: "claude", fetchedAt: Date(timeIntervalSince1970: 0), quotas: [], usageDetail: nil)
        let t100 = ProviderSnapshot(providerId: "claude", fetchedAt: Date(timeIntervalSince1970: 100), quotas: [], usageDetail: nil)
        let t200 = ProviderSnapshot(providerId: "claude", fetchedAt: Date(timeIntervalSince1970: 200), quotas: [], usageDetail: nil)
        try storage.save(t0)
        try storage.save(t100)
        try storage.save(t200)

        let result = try storage.snapshots(providerId: "claude", since: Date(timeIntervalSince1970: 50))

        XCTAssertEqual(result, [t100, t200])
    }

    /// O bastante para ver um mês sem abrir milhares de leituras.
    func test_history_keepsTheLastReadingOfEachStretch() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        for (id, seconds) in [("claude", 100.0), ("claude", 1_000), ("claude", 3_500), ("codex", 3_550), ("claude", 3_700), ("claude", 9_000)] {
            try storage.save(ProviderSnapshot(providerId: id, fetchedAt: Date(timeIntervalSinceReferenceDate: seconds), quotas: [], usageDetail: nil))
        }
        let kept = try storage.history(providerId: "claude", since: Date(timeIntervalSinceReferenceDate: 500), every: 3_600)
        XCTAssertEqual(kept.map(\.fetchedAt.timeIntervalSinceReferenceDate), [3_500, 3_700, 9_000])
    }

    func test_save_preservesFullPrecisionFetchedAt() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        let preciseDate = Date(timeIntervalSinceReferenceDate: 12345.123456789)
        let snapshot = ProviderSnapshot(providerId: "claude", fetchedAt: preciseDate, quotas: [], usageDetail: nil)
        try storage.save(snapshot)
        let latest = try storage.latestSnapshot(providerId: "claude")
        XCTAssertEqual(latest?.fetchedAt, preciseDate)
        XCTAssertEqual(latest, snapshot)
    }

    func test_save_withUsageDetail_roundTrips() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        let snapshot = ProviderSnapshot(
            providerId: "openrouter",
            fetchedAt: Date(timeIntervalSince1970: 500),
            quotas: [QuotaWindow(label: "balance", shape: .creditBalance(remaining: 12.5, currency: "USD"))],
            usageDetail: [UsageDetail(modelId: "m1", promptTokens: 10, completionTokens: 5)]
        )
        try storage.save(snapshot)
        let latest = try storage.latestSnapshot(providerId: "openrouter")
        XCTAssertEqual(latest, snapshot)
    }

    func test_planLabel_roundTrips_andOldRowsWithoutItDecode() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        let snapshot = ProviderSnapshot(
            providerId: "copilot",
            fetchedAt: Date(timeIntervalSince1970: 100),
            quotas: [],
            usageDetail: nil,
            planLabel: "Pro"
        )
        try storage.save(snapshot)
        XCTAssertEqual(try storage.latestSnapshot(providerId: "copilot")?.planLabel, "Pro")

        // Linhas antigas não têm a chave — o decode não pode falhar.
        let legacyJSON = Data(#"{"providerId":"claude","fetchedAt":0,"quotas":[]}"#.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let legacy = try decoder.decode(ProviderSnapshot.self, from: legacyJSON)
        XCTAssertNil(legacy.planLabel)
    }

    /// Trinta dias completos, e dali para trás a última leitura de cada dia, para sempre.
    func test_prune_keepsTheLastReadingOfEachOldDay() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12))!
        func snapshot(_ provider: String, _ hours: Double) -> ProviderSnapshot {
            ProviderSnapshot(providerId: provider, fetchedAt: noon.addingTimeInterval(hours * 3600), quotas: [], usageDetail: nil)
        }
        let morning = snapshot("claude", -3), evening = snapshot("claude", 9), nextDay = snapshot("claude", 24)
        let codex = snapshot("codex", 0)
        let recent = [snapshot("claude", 24 * 40), snapshot("claude", 24 * 40 + 1)]
        for item in [morning, evening, nextDay, codex] + recent { try storage.save(item) }

        try storage.prune(olderThan: noon.addingTimeInterval(24 * 30 * 3600))

        XCTAssertEqual(try storage.snapshots(providerId: "claude", since: .distantPast), [evening, nextDay] + recent)
        XCTAssertEqual(try storage.snapshots(providerId: "codex", since: .distantPast), [codex])
    }

    func test_deleteSnapshots_removesOnlyThatProvider() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        let extra = ProviderSnapshot(providerId: "claude#abc123", fetchedAt: Date(timeIntervalSince1970: 100), quotas: [], usageDetail: nil)
        let legacy = ProviderSnapshot(providerId: "claude", fetchedAt: Date(timeIntervalSince1970: 100), quotas: [], usageDetail: nil)
        try storage.save(extra)
        try storage.save(legacy)

        try storage.deleteSnapshots(providerId: "claude#abc123")

        XCTAssertEqual(try storage.snapshots(providerId: "claude#abc123", since: .distantPast), [])
        XCTAssertEqual(try storage.snapshots(providerId: "claude", since: .distantPast), [legacy])
    }

    func test_prune_atExactCutoff_keepsSnapshotAtCutoff() throws {
        let storage = try SQLiteStorage(path: ":memory:")
        let cutoff = Date(timeIntervalSince1970: 1000)
        let atCutoff = [cutoff, cutoff.addingTimeInterval(1)].map {
            ProviderSnapshot(providerId: "claude", fetchedAt: $0, quotas: [], usageDetail: nil)
        }
        for snapshot in atCutoff { try storage.save(snapshot) }

        try storage.prune(olderThan: cutoff)

        XCTAssertEqual(try storage.snapshots(providerId: "claude", since: .distantPast), atCutoff)
    }
}

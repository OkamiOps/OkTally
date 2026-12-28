import GRDB
import XCTest
@testable import OkTally

final class TokenHistoryStoreTests: XCTestCase {
    private func day(_ day: String, _ tokens: Int) -> DailyTokens { DailyTokens(day: day, tokens: tokens) }

    func test_merge_keepsTheDaysTheSourceForgot() throws {
        let store = try TokenHistoryStore(path: ":memory:")
        _ = try store.merge([day("2026-11-01", 100), day("2026-12-01", 50)], providerId: "claude")

        let days = try store.merge([day("2026-12-01", 50), day("2026-12-02", 7)], providerId: "claude")

        XCTAssertEqual(days, [day("2026-11-01", 100), day("2026-12-01", 50), day("2026-12-02", 7)])
    }

    /// O dia de hoje cresce a cada leitura; um dia que encolhe é a fonte apagando registros.
    func test_merge_aDayOnlyGrows() throws {
        let store = try TokenHistoryStore(path: ":memory:")
        _ = try store.merge([day("2026-12-01", 50)], providerId: "claude")

        XCTAssertEqual(try store.merge([day("2026-12-01", 80)], providerId: "claude"), [day("2026-12-01", 80)])
        XCTAssertEqual(try store.merge([day("2026-12-01", 30)], providerId: "claude"), [day("2026-12-01", 80)])
        XCTAssertEqual(try store.merge([], providerId: "claude"), [day("2026-12-01", 80)])
    }

    /// Guardado para sempre, um dia inventado por uma API ficaria para sempre no calendário.
    func test_merge_refusesWhatIsNotADay() throws {
        let store = try TokenHistoryStore(path: ":memory:")

        let days = try store.merge([day("1798459200", 5), day("", 5), day("2026-12-01", 0), day("2026-12-02", 5)], providerId: "codex")

        XCTAssertEqual(days, [day("2026-12-02", 5)])
    }

    func test_accountsDoNotMix_andDeleteTakesOnlyOne() throws {
        let store = try TokenHistoryStore(path: ":memory:")
        _ = try store.merge([day("2026-12-01", 1)], providerId: "codex")
        _ = try store.merge([day("2026-12-01", 2)], providerId: "codex#abc123")

        try store.delete(providerId: "codex#abc123")

        XCTAssertEqual(try store.merge([], providerId: "codex"), [day("2026-12-01", 1)])
        XCTAssertEqual(try store.merge([], providerId: "codex#abc123"), [])
    }

    func test_everythingSurvivesRelaunch_includingTheModels() throws {
        let path = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).sqlite").path
        let opus = UsageDetail(modelId: "claude-opus-5", promptTokens: 1, completionTokens: 2, cacheReadTokens: 3,
                               cacheWriteTokens: 4, cacheWrite1hTokens: 5)
        _ = try TokenHistoryStore(path: path).merge([DailyTokens(day: "2026-12-01", tokens: 15, models: [opus])], providerId: "claude")

        XCTAssertEqual(try TokenHistoryStore(path: path).merge([], providerId: "claude"), [day("2026-12-01", 15)])
        let models = try DatabaseQueue(path: path).read { try Data.fetchOne($0, sql: "SELECT models FROM token_days") }
        XCTAssertEqual(try JSONDecoder().decode([UsageDetail].self, from: try XCTUnwrap(models)), [opus])
    }
}

final class DatabaseRecoveryTests: XCTestCase {
    private func tempPath() -> String {
        FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).sqlite").path
    }

    func test_healthyDatabase_opensWithItsHistory() throws {
        let path = tempPath()
        let snapshot = ProviderSnapshot(providerId: "claude", fetchedAt: Date(timeIntervalSince1970: 100), quotas: [], usageDetail: nil)
        try SQLiteStorage(path: path).save(snapshot)

        let storage = try XCTUnwrap(DatabaseRecovery.open(path) { try SQLiteStorage(path: $0) })

        XCTAssertEqual(try storage.latestSnapshot(providerId: "claude"), snapshot)
    }

    func test_damagedDatabase_isSetAsideNotDeleted() throws {
        let path = tempPath()
        let damaged = Data("isto não é um banco, mas é o único histórico que existe".utf8)
        try damaged.write(to: URL(filePath: path))

        let storage = try XCTUnwrap(DatabaseRecovery.open(path) { try SQLiteStorage(path: $0) })

        XCTAssertNoThrow(try storage.save(ProviderSnapshot(providerId: "claude", fetchedAt: Date(), quotas: [], usageDetail: nil)))
        XCTAssertEqual(FileManager.default.contents(atPath: path + ".damaged"), damaged)
    }

    /// Travado, sem espaço ou sem permissão, o arquivo está bom. Mexer nele aqui era como o
    /// histórico sumia.
    func test_databaseThatJustCannotOpenNow_isLeftAlone() throws {
        let path = tempPath()
        let healthy = Data("um banco bom".utf8)
        try healthy.write(to: URL(filePath: path))
        struct Locked: Error {}

        let storage: SQLiteStorage? = DatabaseRecovery.open(path) { _ in throw Locked() }

        XCTAssertNil(storage)
        XCTAssertEqual(FileManager.default.contents(atPath: path), healthy)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path + ".damaged"))
    }
}

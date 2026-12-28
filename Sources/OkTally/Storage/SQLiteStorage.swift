// Sources/OkTally/Storage/SQLiteStorage.swift
import Foundation
import GRDB

private struct SnapshotRecord: Codable, FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "snapshots"
    static let databaseDateEncodingStrategy: DatabaseDateEncodingStrategy = .timeIntervalSinceReferenceDate
    static let databaseDateDecodingStrategy: DatabaseDateDecodingStrategy = .timeIntervalSinceReferenceDate
    var id: Int64?
    var providerId: String
    var fetchedAt: Date
    var quotasJSON: Data
    var usageDetailJSON: Data?
    var planLabel: String?

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

final class SQLiteStorage: StorageManaging {
    private let dbQueue: DatabaseQueue

    init(path: String) throws {
        dbQueue = try DatabaseQueue(path: path, configuration: .patient)
        try dbQueue.write { db in
            try db.create(table: "snapshots", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("providerId", .text).notNull().indexed()
                t.column("fetchedAt", .double).notNull().indexed()
                t.column("quotasJSON", .blob).notNull()
                t.column("usageDetailJSON", .blob)
                t.column("planLabel", .text)
            }
            // Migração leve para bancos criados antes da coluna existir — `ifNotExists`
            // acima não altera tabelas já criadas.
            if try !db.columns(in: "snapshots").contains(where: { $0.name == "planLabel" }) {
                try db.alter(table: "snapshots") { t in
                    t.add(column: "planLabel", .text)
                }
            }
        }
    }

    func save(_ snapshot: ProviderSnapshot) throws {
        let quotasJSON = try JSONEncoder().encode(snapshot.quotas)
        let usageDetailJSON = try snapshot.usageDetail.map { try JSONEncoder().encode($0) }
        var record = SnapshotRecord(
            id: nil,
            providerId: snapshot.providerId,
            fetchedAt: snapshot.fetchedAt,
            quotasJSON: quotasJSON,
            usageDetailJSON: usageDetailJSON,
            planLabel: snapshot.planLabel
        )
        try dbQueue.write { db in
            try record.insert(db)
        }
    }

    func latestSnapshot(providerId: String) throws -> ProviderSnapshot? {
        try dbQueue.read { db in
            guard let record = try SnapshotRecord
                .filter(Column("providerId") == providerId)
                .order(Column("fetchedAt").desc)
                .fetchOne(db) else { return nil }
            return try Self.decode(record)
        }
    }

    func snapshots(providerId: String, since: Date) throws -> [ProviderSnapshot] {
        // `since` is compared directly against the numeric `fetchedAt` column, so it must be
        // encoded with the same strategy as SnapshotRecord.databaseDateEncodingStrategy
        // (timeIntervalSinceReferenceDate). Date's own DatabaseValueConvertible conformance is
        // NOT strategy-aware (it always uses the deferredToDate string format), so passing `since`
        // directly here would compare a numeric column against a string value.
        let sinceValue = since.timeIntervalSinceReferenceDate
        return try dbQueue.read { db in
            let records = try SnapshotRecord
                .filter(Column("providerId") == providerId && Column("fetchedAt") >= sinceValue)
                .order(Column("fetchedAt").asc)
                .fetchAll(db)
            return try records.map { try Self.decode($0) }
        }
    }

    func history(providerId: String, since: Date, every: TimeInterval) throws -> [ProviderSnapshot] {
        try dbQueue.read { db in
            try SnapshotRecord.fetchAll(db, sql: """
                SELECT * FROM snapshots WHERE id IN (
                    SELECT MAX(id) FROM snapshots WHERE providerId = :id AND fetchedAt >= :since GROUP BY CAST(fetchedAt / :every AS INTEGER))
                ORDER BY fetchedAt
                """, arguments: ["id": providerId, "since": since.timeIntervalSinceReferenceDate, "every": every]).map { try Self.decode($0) }
        }
    }

    func prune(olderThan cutoff: Date) throws {
        // Same encoding-strategy caveat as `snapshots(providerId:since:)`: compare the
        // numeric column against the numerically encoded date, not Date's default string.
        let cutoffValue = cutoff.timeIntervalSinceReferenceDate
        let localDay = "date(fetchedAt + \(Date.timeIntervalBetween1970AndReferenceDate), 'unixepoch', 'localtime')"
        try dbQueue.write { db in
            try db.execute(sql: """
                DELETE FROM snapshots WHERE fetchedAt < :cutoff AND id NOT IN (
                    SELECT MAX(id) FROM snapshots WHERE fetchedAt < :cutoff GROUP BY providerId, \(localDay))
                """, arguments: ["cutoff": cutoffValue])
        }
    }

    func deleteSnapshots(providerId: String) throws {
        _ = try dbQueue.write { db in
            try SnapshotRecord.filter(Column("providerId") == providerId).deleteAll(db)
        }
    }

    private static func decode(_ record: SnapshotRecord) throws -> ProviderSnapshot {
        let quotas = try JSONDecoder().decode([QuotaWindow].self, from: record.quotasJSON)
        let usageDetail = try record.usageDetailJSON.map { try JSONDecoder().decode([UsageDetail].self, from: $0) }
        return ProviderSnapshot(
            providerId: record.providerId,
            fetchedAt: record.fetchedAt,
            quotas: quotas,
            usageDetail: usageDetail,
            planLabel: record.planLabel
        )
    }
}

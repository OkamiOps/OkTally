// Sources/OkTally/Plugins/OpenCode/OpenCodeLocalEstimator.swift
import Foundation
import GRDB

/// Reads OpenCode's own local SQLite store (`~/.local/share/opencode/opencode.db`) to
/// estimate spend within a recent window. This is a sanctioned exception to the "don't
/// depend on third-party app internals" rule, made necessary because OpenCode ships no
/// public balance/usage API (confirmed by reading `sst/opencode` source and probing eight
/// live `console.opencode.ai` routes — see `docs/superpowers/research/plan2-opencode.md`).
/// Degrades gracefully to `nil` whenever the database can't be read as expected — file
/// missing, no table we know, or the database is locked, corrupted, or otherwise
/// unreadable (e.g. `SQLITE_BUSY` because OpenCode's own CLI is writing to it at the same
/// moment). All of those collapse to `nil`; this function never throws or crashes.
///
/// Every number comes from the answers themselves, one row each with its own time, cost,
/// tokens and model, read from both generations of the schema (checked against a real
/// database on 2026-12-28, structure and numbers only — no message content read):
///
/// - `session_message` (OpenCode 2.x): `type = 'assistant'`, model in `data.model`;
/// - `message` (1.x): `data.role = 'assistant'`, model in `data.providerID`/`data.modelID`.
///
/// The upgrade to 2.x copies the old rows into the new table under the same ids and leaves
/// the originals behind, hence the `NOT IN`. The running totals on the `session` rows are
/// not used: they only know when a conversation was *last* touched, so resuming one moved
/// all of its past usage to that day.
protocol OpenCodeLocalEstimating {
    /// What OpenCode itself billed (its Go plan and Zen credits: `opencode-go`, `opencode`), which
    /// is what its plan's budgets limit. Answers paid through another provider's account
    /// (xAI, Alibaba, OpenRouter…) don't touch them.
    func spentInCurrentWindow(windowHours: Int, now: Date) -> Decimal?
    /// Per-model token totals inside the window, for cost estimation. `nil` on any DB
    /// problem (same degradation contract as `spentInCurrentWindow`).
    func modelTokens(windowHours: Int, now: Date) -> [UsageDetail]?
    /// Total de tokens por dia (para o painel de análise). `nil` on any DB problem.
    func dailyTokens(windowDays: Int, now: Date) -> [DailyTokens]?
}

extension OpenCodeLocalEstimating {
    /// Defaults so alternative estimators (and older test stubs) without token data keep
    /// compiling — "no data" is always a valid answer.
    func modelTokens(windowHours: Int, now: Date) -> [UsageDetail]? { nil }
    func dailyTokens(windowDays: Int, now: Date) -> [DailyTokens]? { nil }
}

final class OpenCodeLocalEstimator: OpenCodeLocalEstimating {
    private let dbPath: String

    init(dbPath: String = NSHomeDirectory() + "/.local/share/opencode/opencode.db") {
        self.dbPath = dbPath
    }

    func spentInCurrentWindow(windowHours: Int, now: Date) -> Decimal? {
        spent(windowHours: windowHours, now: now, where: "model LIKE 'opencode%'")
    }

    /// Everything run through OpenCode, whoever billed it.
    func totalSpent(windowHours: Int, now: Date) -> Decimal? {
        spent(windowHours: windowHours, now: now, where: "TRUE")
    }

    private func spent(windowHours: Int, now: Date, where filter: String) -> Decimal? {
        answers(since: now.addingTimeInterval(-Double(windowHours) * 3600)) { db, answers in
            Decimal(try Double.fetchOne(db, sql: "\(answers) SELECT SUM(cost) FROM answers WHERE \(filter)") ?? 0)
        }
    }

    func modelTokens(windowHours: Int, now: Date) -> [UsageDetail]? {
        answers(since: now.addingTimeInterval(-Double(windowHours) * 3600)) { db, answers in
            try Row.fetchAll(db, sql: """
                \(answers) SELECT model, SUM(input) AS input, SUM(output) AS output
                FROM answers WHERE model IS NOT NULL GROUP BY model
                """).map { UsageDetail(modelId: $0["model"], promptTokens: $0["input"] ?? 0, completionTokens: $0["output"] ?? 0) }
        }
    }

    /// Tokens processados por dia local: input + output + reasoning + cache.
    func dailyTokens(windowDays: Int, now: Date) -> [DailyTokens]? {
        answers(since: now.addingTimeInterval(-Double(windowDays) * 24 * 3600)) { db, answers in
            try Row.fetchAll(db, sql: """
                \(answers) SELECT date(at / 1000, 'unixepoch', 'localtime') AS day, SUM(input + output + other) AS total
                FROM answers GROUP BY day HAVING total > 0 ORDER BY day
                """).map { DailyTokens(day: $0["day"], tokens: $0["total"]) }
        }
    }

    /// Abre o banco só para leitura e entrega a tabela `answers(at, cost, model, input,
    /// output, other)`, uma linha por resposta desde `since`, já como `WITH` de SQL.
    private func answers<Value>(since: Date, _ read: (Database, String) throws -> Value) -> Value? {
        guard FileManager.default.fileExists(atPath: dbPath) else { return nil }
        var config = Configuration()
        config.readonly = true
        guard let dbQueue = try? DatabaseQueue(path: dbPath, configuration: config) else { return nil }

        let start = Int64(since.timeIntervalSince1970 * 1000)
        let numbers = """
            time_created AS at,
            COALESCE(json_extract(data, '$.cost'), 0) AS cost,
            COALESCE(json_extract(data, '$.tokens.input'), 0) AS input,
            COALESCE(json_extract(data, '$.tokens.output'), 0) AS output,
            COALESCE(json_extract(data, '$.tokens.reasoning'), 0)
                + COALESCE(json_extract(data, '$.tokens.cache.read'), 0)
                + COALESCE(json_extract(data, '$.tokens.cache.write'), 0) AS other
            """
        return (try? dbQueue.read { db -> Value? in
            let hasNew = try db.tableExists("session_message")
            let hasOld = try db.tableExists("message")
            var parts: [String] = []
            if hasNew {
                parts.append("""
                    SELECT \(numbers), json_extract(data, '$.model.providerID') || '/' || json_extract(data, '$.model.id') AS model
                    FROM session_message WHERE type = 'assistant' AND time_created >= \(start)
                    """)
            }
            if hasOld {
                parts.append("""
                    SELECT \(numbers), json_extract(data, '$.providerID') || '/' || json_extract(data, '$.modelID') AS model
                    FROM message WHERE json_extract(data, '$.role') = 'assistant' AND time_created >= \(start)
                    \(hasNew ? "AND id NOT IN (SELECT id FROM session_message)" : "")
                    """)
            }
            guard !parts.isEmpty else { return nil }
            return try read(db, "WITH answers AS (\(parts.joined(separator: " UNION ALL ")))")
        }) ?? nil
    }
}

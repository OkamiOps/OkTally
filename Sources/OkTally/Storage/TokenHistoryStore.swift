// Sources/OkTally/Storage/TokenHistoryStore.swift
import Foundation
import GRDB

protocol TokenHistoryStoring {
    /// Junta o que uma fonte contou agora com o que já se sabia, guarda e devolve tudo, do
    /// dia mais antigo ao mais novo.
    func merge(_ days: [DailyTokens], providerId: String) throws -> [DailyTokens]
    /// Apaga o histórico de uma conta que saiu.
    func delete(providerId: String) throws
}

/// O total de tokens de cada dia, por conta, guardado para sempre.
///
/// As fontes esquecem: o Claude Code apaga as conversas de terminal com mais de 30 dias (o
/// padrão dele) e o Cursor só responde pelos últimos 35. O que não for guardado aqui a tempo
/// não volta.
///
/// O total de um dia só sobe. Hoje cresce a cada leitura; um dia passado que encolhe é a
/// fonte apagando registros, e vale o que já se tinha visto.
///
/// Fica num arquivo separado do `usage.sqlite`, que é reescrito a cada minuto e pode ser
/// refeito do zero; este não pode.
final class TokenHistoryStore: TokenHistoryStoring {
    private let dbQueue: DatabaseQueue

    init(path: String) throws {
        dbQueue = try DatabaseQueue(path: path, configuration: .patient)
        try dbQueue.write { db in
            try db.create(table: "token_days", options: [.ifNotExists, .withoutRowID]) { t in
                t.column("providerId", .text).notNull()
                t.column("day", .text).notNull()
                t.column("tokens", .integer).notNull()
                // Os modelos do dia, quando a fonte os separa. Nenhuma tela os lê ainda: ficam
                // porque depois que a fonte apaga não há de onde tirar o custo de um mês antigo.
                t.column("models", .blob)
                t.primaryKey(["providerId", "day"])
            }
        }
    }

    func merge(_ days: [DailyTokens], providerId: String) throws -> [DailyTokens] {
        try dbQueue.write { db in
            var known: [String: DailyTokens] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT day, tokens, models FROM token_days WHERE providerId = ?", arguments: [providerId]) {
                let models = (row["models"] as Data?).flatMap { try? JSONDecoder().decode([UsageDetail].self, from: $0) }
                known[row["day"]] = DailyTokens(day: row["day"], tokens: row["tokens"], models: models)
            }
            for day in days where day.tokens > known[day.day]?.tokens ?? 0 && Self.isDay(day.day) {
                known[day.day] = day
                try db.execute(
                    sql: "INSERT OR REPLACE INTO token_days (providerId, day, tokens, models) VALUES (?, ?, ?, ?)",
                    arguments: [providerId, day.day, day.tokens, try day.models.map { try JSONEncoder().encode($0) }]
                )
            }
            return known.values.sorted { $0.day < $1.day }
        }
    }

    func delete(providerId: String) throws {
        try dbQueue.write { db in
            try db.execute(sql: "DELETE FROM token_days WHERE providerId = ?", arguments: [providerId])
        }
    }

    /// As datas vêm de APIs sem contrato, e um valor torto aqui ficaria para sempre.
    private static func isDay(_ text: String) -> Bool {
        text.wholeMatch(of: #/\d{4}-\d{2}-\d{2}/#) != nil
    }
}

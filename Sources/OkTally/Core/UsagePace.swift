import Foundation

/// Quanto uma cota costuma gastar por dia.
enum UsagePace {
    /// Menos do que isto de leituras não faz uma média.
    private static let minimumHours = 24.0

    /// A média do último ciclo inteiro (uma semana, um mês), sem parar na renovação. Sem um dia de
    /// leituras, a deste ciclo: o provedor já diz quanto se gastou desde que renovou.
    static func usual(_ window: QuotaWindow, history: [ProviderSnapshot], now: Date) -> Double? {
        guard let cycle = cycleHours(of: window) else { return nil }
        let since = now.addingTimeInterval(-cycle * 3600)
        let readings = history.compactMap { snapshot -> Reading? in
            guard snapshot.fetchedAt >= since, snapshot.fetchedAt <= now else { return nil }
            return snapshot.quotas.first { $0.label == window.label }.flatMap { Reading($0, at: snapshot.fetchedAt) }
        }
        if let first = readings.first, let last = readings.last, last.date.timeIntervalSince(first.date) >= minimumHours * 3600 {
            let spent = zip(readings, readings.dropFirst()).reduce(0) { $0 + use(from: $1.0, to: $1.1) }
            return spent / last.date.timeIntervalSince(first.date) * 86400
        }
        guard let used = window.shape.usedPercent, used.isFinite, let reset = window.shape.resetAt else { return nil }
        let elapsed = cycle - reset.timeIntervalSince(now) / 3600
        return elapsed >= minimumHours ? used / elapsed * 24 : nil
    }

    /// Quanto dura um ciclo desta cota, em horas.
    static func cycleHours(of window: QuotaWindow) -> Double? {
        if case .rollingWindow(_, _, let start, let end) = window.shape {
            let hours = end.timeIntervalSince(start) / 3600
            if hours > 0.5, hours < 24 * 370 { return hours }
        }
        switch window.renewalCadence {
        case .weekly: return 168
        case .monthly:
            guard let end = window.shape.resetAt, let start = Calendar.current.date(byAdding: .month, value: -1, to: end) else { return 720 }
            return end.timeIntervalSince(start) / 3600
        case nil: return nil
        }
    }

    private struct Reading {
        let date: Date
        let used: Double
        let reset: Date?

        init?(_ window: QuotaWindow, at date: Date) {
            guard let used = window.shape.usedPercent, used.isFinite, !window.shape.isEstimated else { return nil }
            self.date = date
            self.used = min(100, max(0, used))
            reset = window.shape.resetAt
        }
    }

    /// O gasto entre duas leituras. Se renovou no meio, só dá para contar o que se usou depois.
    private static func use(from a: Reading, to b: Reading) -> Double {
        if let reset = a.reset, reset <= b.date { return b.used }
        // Caiu bastante antes da data: o provedor zerou a cota. Um pouquinho é arredondamento.
        return b.used >= a.used ? b.used - a.used : a.used - b.used > 5 ? b.used : 0
    }
}

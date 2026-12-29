import Foundation

/// Uma cota ao longo do tempo: onde está agora, para onde vai no ritmo de uso e quando renova.
/// Todo gráfico, barra e frase do app sai daqui. O tempo é em horas a partir de agora.
struct QuotaCourse: Equatable {
    /// Quanto resta agora, de 0 a 100.
    var left: Double
    /// Quanto se gasta por dia, em pontos. `nil` = ainda não há leituras bastantes para dizer.
    var pace: Double?
    /// Quando renova. `nil` = o provedor não informa.
    var reset: Double?
    /// A duração de um ciclo.
    var cycle: Double
    /// Acabar tão perto da renovação conta como chegar até ela.
    var tolerance: Double = 6

    struct Point: Equatable {
        /// Quanto resta.
        let left: Double
        /// Quanto disso sobra quando renovar.
        let keep: Double
        /// Quanto falta para chegar até a renovação.
        let miss: Double
    }

    /// A hora em que acaba, se for antes de renovar.
    var endsAt: Double? {
        guard let pace, pace > 0 else { return nil }
        let end = left / pace * 24
        guard let reset else { return end }
        return reset - end > tolerance ? end : nil
    }

    /// Quanto tempo fica sem cota até renovar.
    var gap: Double {
        guard let endsAt, let reset else { return 0 }
        return reset - endsAt
    }

    /// Quanto sobra quando renovar.
    var spare: Double { max(0, left - (pace ?? 0) * (reset ?? 0) / 24) }

    /// Quanto dá para gastar por dia e ainda chegar até a renovação.
    var safePace: Double? {
        guard let reset, reset > 0 else { return nil }
        return left / reset * 24
    }

    /// O ritmo dos próximos ciclos: o de agora ou a média deste, o que for menor. Um dia pesado
    /// não vira a semana seguinte inteira.
    var usualPace: Double {
        guard let pace else { return 0 }
        // Um ciclo que mal começou não tem média.
        guard let reset, cycle - reset >= 24 else { return pace }
        return min(pace, (100 - left) / ((cycle - reset) / 24))
    }

    func at(_ hours: Double) -> Point {
        guard let pace else { return Point(left: left, keep: left, miss: 0) }
        guard let reset else {
            let now = max(0, left - pace * hours / 24)
            return Point(left: now, keep: now, miss: 0)
        }
        if hours < reset {
            let now = max(0, left - pace * hours / 24), need = pace * (reset - hours) / 24
            return point(left: now, need: need, short: endsAt != nil)
        }
        let into = (hours - reset).truncatingRemainder(dividingBy: cycle), pace2 = usualPace
        let now = max(0, 100 - pace2 * into / 24), need = pace2 * (cycle - into) / 24
        return point(left: now, need: need, short: need - now > pace2 * tolerance / 24)
    }

    private func point(left: Double, need: Double, short: Bool) -> Point {
        Point(left: left, keep: max(0, left - need), miss: short ? max(0, min(100, need) - left) : 0)
    }

    /// Até quando a cota dura vista de `hours`: a hora em que acaba ou, se chegar, a renovação.
    func lasts(from hours: Double = 0) -> (until: Double, runsOut: Bool)? {
        if let endsAt, hours < endsAt { return (endsAt, true) }
        guard let reset else { return nil }
        guard hours >= reset else { return (reset, false) }
        return (reset + cycle * (floor((hours - reset) / cycle) + 1), false)
    }
}

extension Double {
    /// O que resta, em por cento inteiros. 100 e 0 só quando é verdade: com 10 de 10.000 créditos
    /// gastos ainda restam 99,9%, e "100%" pareceria uma leitura que não andou.
    var wholeLeft: Int {
        let whole = Int(rounded())
        if whole == 100, self < 100 { return 99 }
        if whole == 0, self > 0 { return 1 }
        return whole
    }
}

import Foundation

/// O que a tela de consumo diz por escrito.
struct UsageWords {
    let moment: Moment
    let year: UsageYear

    private var portuguese: Bool { moment.language == .portuguese }
    private func text(_ key: String) -> String { moment.language.text(key) }
    private func text(_ key: String, _ args: CVarArg...) -> String { String(format: moment.language.text(key), arguments: args) }
    func short(_ tokens: Int) -> String { TokenText.short(tokens, language: moment.language) }
    func long(_ tokens: Int) -> String { TokenText.long(tokens, language: moment.language) }

    // MARK: - Dias e semanas

    /// "hoje", "ontem", "na segunda, 2 de novembro", "na semana de 2 a 8 nov".
    func within(_ span: Range<Int>) -> String {
        guard span.count == 1 else { return text("na semana de %@", range(span)) }
        let date = year.date(span.lowerBound)
        switch year.today - span.lowerBound {
        case 0: return text("hoje")
        case 1: return text("ontem")
        default:
            let day = "\(moment.weekday(date, long: true)), \(moment.fullDay(date))"
            guard portuguese else { return "on " + day }
            return (year.calendar.isDateInWeekend(date) ? "no " : "na ") + day
        }
    }

    /// "2 nov", "2 a 8 nov", "hoje".
    func label(_ span: Range<Int>) -> String {
        guard span.count == 1 else { return range(span) }
        return span.lowerBound == year.today ? text("hoje") : moment.shortDay(year.date(span.lowerBound))
    }

    /// "seg, 2 de nov".
    func date(_ day: Int) -> String { moment.calendarDay(year.date(day)) }

    private func range(_ span: Range<Int>) -> String {
        let a = year.date(span.lowerBound), b = year.date(span.upperBound - 1), same = moment.month(a) == moment.month(b)
        let first = year.calendar.component(.day, from: a), last = year.calendar.component(.day, from: b)
        if portuguese { return same ? "\(first) a \(moment.shortDay(b))" : "\(moment.shortDay(a)) a \(moment.shortDay(b))" }
        return same ? "\(moment.shortDay(a))–\(last)" : "\(moment.shortDay(a)) – \(moment.shortDay(b))"
    }

    /// O que escrever embaixo de cada coluna. A maioria fica sem nada.
    func axis(_ columns: [Range<Int>], _ period: UsageYear.Period) -> [Int: String] {
        var labels: [Int: String] = [:]
        var lastMonth: String?
        for (index, span) in columns.enumerated() {
            let back = columns.count - 1 - index, date = year.date(span.lowerBound)
            switch period {
            case .month:
                guard back % 7 == 0 else { continue }
                // O mês só aparece na ponta e quando ele muda.
                let day = year.calendar.component(.day, from: date)
                labels[index] = back == 0 ? text("hoje") : back == 28 || day < 8 ? moment.shortDay(date) : "\(day)"
            case .quarter:
                guard back % 2 == 0 else { continue }
                labels[index] = back == 0 ? text("esta semana") : moment.shortDay(date)
            case .year:
                let end = year.date(span.upperBound - 1), month = moment.month(end)
                guard month != lastMonth, year.calendar.component(.day, from: end) < 15 else { continue }
                lastMonth = month
                labels[index] = month
            }
        }
        return labels
    }

    // MARK: - Frases

    private func period(_ period: UsageYear.Period) -> String {
        switch period {
        case .month: return text("em 30 dias")
        case .quarter: return text("em 90 dias")
        case .year: return text("em 12 meses")
        }
    }

    /// O título. `focus` é o dia ou a semana escolhida, e `solo` a fonte.
    func title(_ tokens: Int, in period: UsageYear.Period, focus: Range<Int>?, solo: String?) -> String {
        let when = focus.map(within) ?? self.period(period)
        if tokens == 0 { return solo.map { text("%@: nada %@.", $0, when) } ?? text("Nenhum token %@.", when) }
        if let solo { return text("%@: %@ %@.", solo, long(tokens), when) }
        if focus != nil { return text("%@ %@.", long(tokens), when) }
        return text(TokenText.takesPreposition(tokens) ? "%@ de tokens %@." : "%@ tokens %@.", long(tokens), when)
    }

    /// "Cursor até julho, Codex em agosto, Claude desde setembro."
    func story(_ span: Range<Int>) -> String? {
        let story = year.leaders(span)
        guard let only = story.first else { return nil }
        if story.count == 1 { return text("Quem você mais usou: %@.", only.name) }
        let parts = story.enumerated().map { index, part in
            let to = moment.month(part.to, long: true)
            if index == story.count - 1 { return text("%@ desde %@", part.name, moment.month(part.from, long: true)) }
            return text(moment.month(part.from) == moment.month(part.to) ? "%@ em %@" : "%@ até %@", part.name, to)
        }
        return text("Quem você mais usou: %@.", parts.joined(separator: ", "))
    }

    func biggestDay(_ day: Int, of solo: String?) -> String {
        let date = moment.fullDay(year.date(day))
        return solo.map { text("O maior dia do %@ foi %@: %@.", $0, date, long(year.days(of: year.sources.first { $0.name == solo }?.id)[day])) }
            ?? text("Seu maior dia foi %@: %@.", date, long(year.days()[day]))
    }

    func streak(_ streak: (now: Int, record: Int)) -> String {
        if streak.now < 2 { return text("Recorde: %d dias seguidos", streak.record) }
        return streak.now >= streak.record ? text("%d dias seguidos, o seu recorde", streak.now) : text("%d dias seguidos", streak.now)
    }

    /// "Quinta é o seu dia mais forte."
    func strongest(_ weekday: Int, of solo: String?) -> String {
        let name = weekdayName(weekday, long: true), day = name.prefix(1).uppercased() + name.dropFirst()
        return solo.map { text("%@ é o dia mais forte do %@.", day, $0) } ?? text("%@ é o seu dia mais forte.", day)
    }

    /// 0 é segunda.
    func weekdayName(_ weekday: Int, long: Bool = false) -> String {
        // Qualquer semana serve: a primeira do calendário que começa inteira.
        moment.weekday(year.date((weekday + 1 - year.lead + 7) % 7), long: long)
    }

    /// "Seg", "qua", "sex" ao lado do calendário. 0 é domingo.
    func rowName(_ row: Int) -> String { weekdayName((row + 6) % 7) }
}

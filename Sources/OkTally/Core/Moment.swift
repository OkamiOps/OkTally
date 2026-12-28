import Foundation

/// Como o app fala de um instante: "sex 6h20", "amanhã 23h", "em 12 dias". Curto, e contado a
/// partir de agora.
struct Moment {
    var now: Date
    var language: AppLanguage = .current
    var calendar: Calendar = .current
    /// O Mac mostra 23:00 em vez de 11 PM. Em português é sempre "23h".
    var is24Hour: Bool = Moment.macUses24Hour

    static var macUses24Hour: Bool {
        switch Locale.current.hourCycle {
        case .zeroToTwentyThree, .oneToTwentyFour: return true
        default: return false
        }
    }

    private var portuguese: Bool { language == .portuguese }
    private func text(_ key: String) -> String { language.text(key) }
    private func text(_ key: String, _ args: CVarArg...) -> String { String(format: language.text(key), arguments: args) }

    func date(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3600) }

    /// Quantos dias de calendário separam a data de hoje.
    func dayDistance(_ date: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    // MARK: - Hora

    /// "6h20", "23h"; em inglês, "6:20" ou "6:20 AM".
    func clock(_ date: Date) -> String {
        let rounded = calendar.date(bySetting: .second, value: 0, of: date.addingTimeInterval(-30)) ?? date
        let c = calendar.dateComponents([.hour, .minute], from: rounded), h = c.hour ?? 0, m = c.minute ?? 0
        if portuguese { return m == 0 ? "\(h)h" : "\(h)h" + String(format: "%02d", m) }
        if is24Hour { return "\(h):" + String(format: "%02d", m) }
        let twelve = (h + 11) % 12 + 1, half = h < 12 ? "AM" : "PM"
        return m == 0 ? "\(twelve) \(half)" : "\(twelve):" + String(format: "%02d", m) + " \(half)"
    }

    /// Só a hora cheia: "23h", "23:00", "11 PM".
    func hour(_ date: Date) -> String {
        clock(calendar.dateInterval(of: .hour, for: date)?.start ?? date)
    }

    // MARK: - Dia

    /// "qui", "sáb"; em inglês, "Thu".
    func weekday(_ date: Date, long: Bool = false) -> String {
        format(date, long ? "EEEE" : "EEE").replacingOccurrences(of: ".", with: "").replacingOccurrences(of: "-feira", with: "")
    }

    /// "hoje", "amanhã" ou o dia da semana.
    func day(_ date: Date) -> String {
        switch dayDistance(date) {
        case 0: return text("hoje")
        case 1: return text("amanhã")
        default: return weekday(date)
        }
    }

    /// "sex 6h20", "amanhã 23h".
    func when(_ date: Date) -> String { "\(day(date)) \(clock(date))" }

    /// Como `when`, sem "amanhã": no gráfico o dia já está escrito embaixo.
    func onAxis(_ date: Date) -> String { (dayDistance(date) == 0 ? text("hoje") : weekday(date)) + " " + clock(date) }

    /// O mais curto que ainda diz quando: "12 dias", "23h", "sex 6h".
    func brief(_ date: Date) -> String {
        if isFar(date) { return text("%d dias", daysAhead(date)) }
        return dayDistance(date) == 0 ? clock(date) : "\(day(date)) \(hour(date))"
    }

    /// Longe o bastante para o dia da semana já não dizer qual: numa quarta, "qua" parece hoje.
    func isFar(_ date: Date) -> Bool { dayDistance(date) >= 7 }
    func daysAhead(_ date: Date) -> Int { max(1, Int((date.timeIntervalSince(now) / 86400).rounded())) }

    /// As duas linhas embaixo de uma coluna: "sex" e "6h", ou "em 12" e "dias".
    func stacked(_ date: Date) -> (String, String) {
        if isFar(date) { return (text("em %d", daysAhead(date)), text("dias")) }
        return (dayDistance(date) == 0 ? text("hoje") : weekday(date), hour(date))
    }

    /// "sáb, 5 de dez"; em inglês, "Sat, Dec 5".
    func calendarDay(_ date: Date, weekday: Bool = true) -> String {
        let rest = portuguese ? "\(dayOfMonth(date)) de \(month(date))" : "\(month(date)) \(dayOfMonth(date))"
        return weekday ? "\(self.weekday(date)), \(rest)" : rest
    }

    /// "5 de dezembro"; em inglês, "December 5".
    func fullDay(_ date: Date) -> String {
        portuguese ? "\(dayOfMonth(date)) de \(month(date, long: true))" : "\(month(date, long: true)) \(dayOfMonth(date))"
    }

    /// "5 dez"; em inglês, "Dec 5".
    func shortDay(_ date: Date) -> String { portuguese ? "\(dayOfMonth(date)) \(month(date))" : "\(month(date)) \(dayOfMonth(date))" }

    /// "dez", ou "dezembro".
    func month(_ date: Date, long: Bool = false) -> String { format(date, long ? "MMMM" : "MMM").replacingOccurrences(of: ".", with: "") }

    private func dayOfMonth(_ date: Date) -> Int { calendar.component(.day, from: date) }

    // MARK: - Dentro de uma frase

    /// "hoje", "amanhã", "na sexta", "no sábado", ou "em 12 dias".
    func inSentence(_ date: Date) -> String {
        switch dayDistance(date) {
        case 0: return text("hoje")
        case 1: return text("amanhã")
        default:
            if isFar(date) { return text("em %d dias", daysAhead(date)) }
            guard portuguese else { return "on " + weekday(date, long: true) }
            let isWeekend = calendar.isDateInWeekend(date)
            return (isWeekend ? "no " : "na ") + weekday(date, long: true)
        }
    }

    /// "de manhã", "à noite".
    func partOfDay(_ date: Date) -> String {
        switch calendar.component(.hour, from: date) {
        case ..<5: return text("de madrugada")
        case ..<12: return text("de manhã")
        case ..<18: return text("à tarde")
        default: return text("à noite")
        }
    }

    /// "às 23h"; à uma em ponto, "à 1h".
    func at(_ date: Date) -> String {
        guard portuguese else { return "at " + clock(date) }
        return (calendar.component(.hour, from: date) == 1 ? "à " : "às ") + clock(date)
    }

    // MARK: - Duração

    /// "1 dia e 17 h", "5 h 08", "41 min".
    func duration(_ hours: Double) -> String {
        let hours = max(0, hours), space = "\u{00a0}"
        if hours < 24 {
            var h = Int(hours), m = Int(((hours - Double(h)) * 60).rounded())
            if m == 60 { h += 1; m = 0 }
            if h == 0 { return "\(m)\(space)min" }
            return "\(h)\(space)h" + (m > 0 && h < 10 ? space + String(format: "%02d", m) : "")
        }
        var d = Int(hours / 24), h = Int((hours - Double(d) * 24).rounded())
        if h == 24 { d += 1; h = 0 }
        let days = "\(d)\(space)" + text(d == 1 ? "dia" : "dias")
        return h == 0 ? days : days + (portuguese ? " e " : " ") + "\(h)\(space)h"
    }

    /// "agora mesmo", "há 5 min", "há 3 h", "há 20 dias".
    func ago(_ date: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 60 { return text("agora mesmo") }
        if seconds < 3600 { return text("há %@", "\(Int(seconds / 60))\u{00a0}min") }
        if seconds < 86400 { return text("há %@", "\(Int(seconds / 3600))\u{00a0}h") }
        let d = Int(seconds / 86400)
        return text("há %@", "\(d)\u{00a0}" + text(d == 1 ? "dia" : "dias"))
    }

    /// "hoje, 9h10", "ontem, 18h02", "há 3 dias".
    func past(_ date: Date) -> String {
        switch dayDistance(date) {
        case 0: return text("hoje") + ", " + clock(date)
        case -1: return text("ontem") + ", " + clock(date)
        default: return ago(date)
        }
    }

    private func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: portuguese ? "pt_BR" : "en_US")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = pattern
        return f.string(from: date)
    }
}

extension AppLanguage {
    /// "Claude", "Claude e Devin", "Claude, Devin e Kiro".
    func list(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        guard items.count > 1 else { return last }
        return String(format: text("%@ e %@"), items.dropLast().joined(separator: ", "), last)
    }
}

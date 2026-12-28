import Foundation

/// O que o app diz por escrito sobre as cotas. Uma frase só, com quem e quando.
struct Sentences {
    let moment: Moment

    init(_ moment: Moment) { self.moment = moment }

    private func text(_ key: String) -> String { moment.language.text(key) }
    private func text(_ key: String, _ args: CVarArg...) -> String { String(format: moment.language.text(key), arguments: args) }
    private func day(_ hours: Double) -> String { moment.inSentence(moment.date(hours)) }
    private func dayAndTime(_ hours: Double) -> String { day(hours) + " " + moment.at(moment.date(hours)) }

    /// As que acabam antes de renovar, da primeira à última.
    static func runningOut(_ lanes: [AccountLane]) -> [AccountLane] {
        lanes.filter(\.runsOut).sorted { ($0.main?.course.endsAt ?? 0) < ($1.main?.course.endsAt ?? 0) }
    }

    /// O resumo na ilha aberta: "Claude acaba amanhã, Devin na sexta."
    func verdict(_ lanes: [AccountLane]) -> String {
        let short = Self.runningOut(lanes)
        guard let first = short.first, let end = first.main?.course.endsAt else {
            return lanes.contains(where: \.isReliable) ? text("Tudo chega até a renovação.") : text("Lendo suas cotas…")
        }
        if end <= 0 { return text("%@ acabou.", first.name) }
        switch short.count {
        case 1: return text("%@ acaba %@.", first.name, dayAndTime(end))
        case 2: return text("%@ acaba %@, %@ %@.", first.name, day(end), short[1].name, day(short[1].main?.course.endsAt ?? 0))
        default: return text("%@ acaba %@, e mais %d antes de renovar.", first.name, day(end), short.count - 1)
        }
    }

    /// O título do Horizonte. Com o relógio adiantado, diz como estará naquela hora.
    func headline(_ lanes: [AccountLane], at hours: Double = 0) -> String {
        if hours > 0 {
            let date = moment.date(hours), empty = lanes.filter { $0.isReliable && ($0.main?.course.at(hours).left ?? 100) < 0.5 }.map(\.name)
            let day = moment.dayDistance(date) <= 1 ? moment.day(date) : moment.isFar(date) ? moment.calendarDay(date) : moment.weekday(date, long: true)
            let when = day.prefix(1).uppercased() + day.dropFirst() + ", " + moment.clock(date)
            return empty.isEmpty ? text("%@: todas com cota.", when) : text("%@: %@ sem cota.", when, moment.language.list(empty))
        }
        let short = Self.runningOut(lanes).map(\.name)
        switch short.count {
        case 0: return lanes.contains(where: \.isReliable) ? text("Todas chegam até a renovação.") : text("Lendo suas cotas…")
        case 1: return text("%@ acaba antes de renovar.", short[0])
        case 2, 3: return text("%@ acabam antes de renovar.", moment.language.list(short))
        default: return text("%d contas acabam antes de renovar.", short.count)
        }
    }

    /// Uma conta, inteira, na ilha aberta.
    func about(_ lane: AccountLane) -> String {
        if case .signedOut = lane.state { return text("%@ pediu login de novo.", lane.name) }
        if let balance = lane.balance, lane.isBalanceOnly { return text("%@: %@ de saldo.", lane.name, balance) }
        guard lane.isReliable, let course = lane.main?.course else { return text("%@: sem leitura agora.", lane.name) }
        if lane.sessionRunsOut, let short = lane.short?.course, let end = short.endsAt, let reset = short.reset {
            return text("%@: a sessão acaba %@ e volta %@.", lane.name, moment.at(moment.date(end)), moment.at(moment.date(reset)))
        }
        if let end = course.endsAt, let reset = course.reset {
            return end <= 0
                ? text("%@ acabou e volta %@.", lane.name, dayAndTime(reset))
                : text("%@ acaba %@ e volta %@.", lane.name, dayAndTime(end), dayAndTime(reset))
        }
        guard course.pace != nil, let reset = course.reset else { return text("%@: restam %d%%.", lane.name, Int(course.left.rounded())) }
        return course.spare >= 5
            ? text("%@: vão sobrar %d%% quando renovar, %@.", lane.name, Int(course.spare.rounded()), day(reset))
            : text("%@ chega justo até renovar, %@.", lane.name, day(reset))
    }

    /// O que se escreve em cima da cota no gráfico. Sem ritmo, não se sabe quanto vai sobrar.
    func remainder(_ course: QuotaCourse) -> String {
        text(course.pace == nil ? "restam %d%%" : "sobram %d%%", Int(course.spare.rounded()))
    }

    /// A linha embaixo do nome. `true` = é aviso.
    func status(_ lane: AccountLane) -> (text: String, isAlarm: Bool) {
        switch lane.state {
        case .signedOut: return (text("pediu login"), true)
        case .waiting: return (text("lendo…"), false)
        case .silent: return (text("não informa a cota"), false)
        case .failed: return (text("sem leitura"), false)
        case .stale(let since) where lane.main?.isAssumed == true: return (text("lida %@", moment.ago(since)), false)
        case .fine, .stale: break
        }
        guard let course = lane.main?.course else { return (lane.balance ?? "", false) }
        if let end = course.endsAt { return (end <= 0 ? text("acabou") : text("acaba %@", moment.brief(moment.date(end))), true) }
        if case .stale(let since) = lane.state { return (text("lida %@", moment.ago(since)), false) }
        guard course.pace != nil, course.reset != nil else { return (text("sem previsão ainda"), false) }
        return course.spare >= 5 ? (text("sobram %d%%", Int(course.spare.rounded())), false) : (text("chega justo"), false)
    }
}

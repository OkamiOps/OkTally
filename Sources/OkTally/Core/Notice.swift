import Foundation

/// Um aviso, já escrito.
struct Notice: Equatable {
    let kind: AlertKind
    let accountId: String
    /// A janela de que ele fala, quando fala de uma.
    var window: String?
    let title: String
    let body: String
    /// O que cabe na ilha.
    let short: String
    var isAlarm: Bool { kind != .back && kind != .spare }
}

/// O texto de cada aviso: quem, quando, e o que fazer com isso.
struct NoticeWriter {
    let moment: Moment

    private var language: AppLanguage { moment.language }
    private func text(_ key: String) -> String { language.text(key) }
    private func text(_ key: String, _ args: CVarArg...) -> String { String(format: language.text(key), arguments: args) }
    private func when(_ date: Date) -> String { moment.inSentence(date) + " " + moment.at(date) }

    /// Não chega até a renovação.
    func runsOut(_ id: String, name: String, window: String, endsAt: Date, renewsAt: Date, spare: [String]) -> Notice {
        let who = whole(name, window), far = moment.dayDistance(endsAt) > 1
        var body = text("Só renova %@.", when(renewsAt))
        if let first = spare.first {
            body += " " + (spare.count == 1 ? text("%@ tem sobra.", first) : text("%@ têm sobra.", language.list(spare)))
        }
        return Notice(kind: .pace, accountId: id, window: window, title: text("%@ acaba %@", who, far ? moment.inSentence(endsAt) + " " + moment.partOfDay(endsAt) : when(endsAt)),
                      body: body, short: text("%@ não chega até %@", name, moment.dayDistance(renewsAt) <= 1 || moment.isFar(renewsAt) ? moment.inSentence(renewsAt) : moment.weekday(renewsAt, long: true)))
    }

    /// Passou de um dos cortes, ou acabou.
    func low(_ id: String, name: String, window: String, left: Int, renewsAt: Date?, isEstimated: Bool = false) -> Notice {
        let isOut = left <= 0, who = whole(name, window), span = span(window), title: String
        switch span {
        case nil: title = isOut ? text("%@ acabou", who) : text("%@: restam %d%%", who, left)
        case .session: title = isOut ? text("%@: a sessão acabou", who) : text("%@: restam %d%% da sessão", who, left)
        case .day: title = isOut ? text("%@: a cota do dia acabou", who) : text("%@: restam %d%% do dia", who, left)
        case .week: title = isOut ? text("%@: a cota da semana acabou", who) : text("%@: restam %d%% da semana", who, left)
        case .month: title = isOut ? text("%@: a cota do mês acabou", who) : text("%@: restam %d%% do mês", who, left)
        }
        let body = renewsAt.map { date in
            span == .session ? text("A sessão de 5 h volta %@.", moment.dayDistance(date) == 0 ? moment.at(date) : when(date)) : text("Renova %@.", when(date))
        }
        return Notice(kind: .low, accountId: id, window: window, title: title, body: [isEstimated ? text("É uma estimativa.") : nil, body].compactMap { $0 }.joined(separator: " "),
                      short: isOut ? text("%@ acabou", name) : text("%@ está no fim", name))
    }

    func back(_ id: String, name: String, window: String) -> Notice {
        let body: String
        switch span(window) {
        case nil: body = text("%@ está cheia de novo.", WindowLabelCatalog.displayLabel(Quota.ungrouped(window), in: language))
        case .session: body = text("A sessão de 5 h está cheia de novo.")
        case .day: body = text("A cota do dia está cheia de novo.")
        case .week: body = text("A cota da semana está cheia de novo.")
        case .month: body = text("A cota do mês está cheia de novo.")
        }
        return Notice(kind: .back, accountId: id, window: window, title: text("%@ voltou", grouped(name, window)), body: body, short: text("%@ voltou", name))
    }

    func spare(_ id: String, name: String, window: String, percent: Int, renewsAt: Date) -> Notice {
        let hours = max(1, Int((renewsAt.timeIntervalSince(moment.now) / 3600).rounded()))
        return Notice(kind: .spare, accountId: id, window: window, title: text("%@ vai sobrar %d%%", whole(name, window), percent),
                      body: hours == 1 ? text("Renova em 1 hora. Dá para usar sem dó.") : text("Renova em %d horas. Dá para usar sem dó.", hours), short: text("%@ vai sobrar", name))
    }

    func lowBalance(_ id: String, name: String, window: String?, amount: Decimal, currency: String = "USD", limit: Decimal) -> Notice {
        Notice(kind: .balance, accountId: id, window: window, title: text("%@: saldo de %@", name, MoneyText.exact(amount, currency, language: language)),
               body: text("Ficou abaixo de %@.", MoneyText.short(limit, currency, language: language)), short: text("%@ com pouco saldo", name))
    }

    func signedOut(_ id: String, name: String, lastGood: Date?) -> Notice {
        Notice(kind: .signedOut, accountId: id, title: text("%@ pediu login de novo", name), body: lastGood.map(self.lastGood) ?? text("Tentei renovar sozinho e não deu."),
               short: text("%@ pediu login", name))
    }

    /// "O último número bom é de ontem, 18h02."
    func lastGood(_ date: Date) -> String {
        let distance = moment.dayDistance(date)
        if distance == 0 || distance == -1 { return text("O último número bom é de %@.", moment.past(date)) }
        return text("O último número bom é de %@.", text("%d dias atrás", -distance))
    }

    /// "Antigravity Claude/GPT": a família de modelos entra no nome.
    private func grouped(_ name: String, _ window: String) -> String { Quota.group(window).map { "\(name) \($0)" } ?? name }

    /// Com o pedaço do plano entre parênteses, quando a cota é de um só: "Claude (Opus semanal)".
    private func whole(_ name: String, _ window: String) -> String {
        let label = Quota.ungrouped(window), who = grouped(name, window)
        return Quota.isPartial(label) ? "\(who) (\(WindowLabelCatalog.displayLabel(label, in: language)))" : who
    }

    /// De quanto em quanto tempo ela renova. `nil` = é de um pedaço do plano, e o nome já diz qual.
    private func span(_ window: String) -> Quota.Span? {
        let label = Quota.ungrouped(window)
        return Quota.isPartial(label) ? nil : Quota.span(label: label, cadence: nil)
    }
}

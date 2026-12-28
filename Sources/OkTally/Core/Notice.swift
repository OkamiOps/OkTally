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
        let who = Self.name(name, window), far = moment.dayDistance(endsAt) > 1
        var body = text("Só renova %@.", when(renewsAt))
        if let first = spare.first {
            body += " " + (spare.count == 1 ? text("%@ tem sobra.", first) : text("%@ têm sobra.", language.list(spare)))
        }
        return Notice(kind: .pace, accountId: id, window: window, title: text("%@ acaba %@", who, far ? moment.inSentence(endsAt) + " " + moment.partOfDay(endsAt) : when(endsAt)),
                      body: body, short: text("%@ não chega até %@", name, moment.dayDistance(renewsAt) <= 1 || moment.isFar(renewsAt) ? moment.inSentence(renewsAt) : moment.weekday(renewsAt, long: true)))
    }

    /// Passou de um dos cortes, ou acabou.
    func low(_ id: String, name: String, window: String, left: Int, renewsAt: Date?, isEstimated: Bool = false) -> Notice {
        let isOut = left <= 0, span = Quota.span(label: window, cadence: nil), title: String
        switch (Self.isWhole(window), span) {
        case (false, _): title = isOut ? text("%@ acabou", Self.name(name, window)) : text("%@: restam %d%%", Self.name(name, window), left)
        case (_, .session): title = isOut ? text("%@: a sessão acabou", name) : text("%@: restam %d%% da sessão", name, left)
        case (_, .day): title = isOut ? text("%@: a cota do dia acabou", name) : text("%@: restam %d%% do dia", name, left)
        case (_, .week): title = isOut ? text("%@: a cota da semana acabou", name) : text("%@: restam %d%% da semana", name, left)
        case (_, .month): title = isOut ? text("%@: a cota do mês acabou", name) : text("%@: restam %d%% do mês", name, left)
        }
        let body = renewsAt.map { date in
            span == .session && Self.isWhole(window) ? text("A sessão de 5 h volta %@.", moment.dayDistance(date) == 0 ? moment.at(date) : when(date)) : text("Renova %@.", when(date))
        }
        return Notice(kind: .low, accountId: id, window: window, title: title, body: [isEstimated ? text("É uma estimativa.") : nil, body].compactMap { $0 }.joined(separator: " "),
                      short: isOut ? text("%@ acabou", name) : text("%@ está no fim", name))
    }

    func back(_ id: String, name: String, window: String) -> Notice {
        let body: String
        switch (Self.isWhole(window), Quota.span(label: window, cadence: nil)) {
        case (false, _): body = text("%@ está cheia de novo.", WindowLabelCatalog.displayLabel(window, in: language))
        case (_, .session): body = text("A sessão de 5 h está cheia de novo.")
        case (_, .day): body = text("A cota do dia está cheia de novo.")
        case (_, .week): body = text("A cota da semana está cheia de novo.")
        case (_, .month): body = text("A cota do mês está cheia de novo.")
        }
        return Notice(kind: .back, accountId: id, window: window, title: text("%@ voltou", name), body: body, short: text("%@ voltou", name))
    }

    func spare(_ id: String, name: String, window: String, percent: Int, renewsAt: Date) -> Notice {
        let hours = max(1, Int((renewsAt.timeIntervalSince(moment.now) / 3600).rounded()))
        return Notice(kind: .spare, accountId: id, window: window, title: text("%@ vai sobrar %d%%", Self.name(name, window), percent),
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

    /// Fala da conta inteira, e não de um pedaço dela (um modelo, um grupo)?
    private static func isWhole(_ window: String) -> Bool { Quota.group(window) == nil && !Quota.isPartial(window) }

    private static func name(_ name: String, _ window: String) -> String {
        isWhole(window) ? name : "\(name) (\(WindowLabelCatalog.displayLabel(window)))"
    }
}

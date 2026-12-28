import Foundation

/// Uma cota de uma conta, pronta para desenhar.
struct Quota: Equatable, Identifiable {
    /// Quanto dura um ciclo, o que decide a régua do gráfico e as palavras.
    enum Span: Int, Comparable {
        case session, day, week, month
        static func < (a: Span, b: Span) -> Bool { a.rawValue < b.rawValue }
        var isShort: Bool { self <= .day }
    }

    struct TrailPoint: Equatable {
        /// Horas a partir de agora, sempre no passado.
        let hours: Double
        let left: Double
    }

    /// O nome cru que o provedor dá à janela: é a chave das preferências.
    let label: String
    let span: Span
    var course: QuotaCourse
    var isEstimated = false
    /// Renovou depois da última leitura: o que se mostra é o começo de um ciclo, e não uma medida.
    var isAssumed = false
    var trail: [TrailPoint] = []

    var id: String { label }

    /// O que já foi, de `hours` até agora, para desenhar uma linha.
    func past(from hours: Double) -> [TrailPoint] {
        var points = trail.filter { $0.hours > hours && $0.hours < 0 } + [TrailPoint(hours: 0, left: course.left)]
        if let before = trail.last(where: { $0.hours <= hours }), let next = points.first {
            let share = next.hours > before.hours ? (hours - before.hours) / (next.hours - before.hours) : 0
            points.insert(.init(hours: hours, left: before.left + (next.left - before.left) * share), at: 0)
        }
        return points
    }

    /// "Semanal", "5 h", "Opus semanal".
    var title: String { Self.words(label) }

    /// No meio de uma frase: "cota semanal", "cota Opus semanal".
    var phrase: String { LF("cota %@", title.contains(" ") ? title : title.lowercased()) }

    /// Mais curto quando todas são do mesmo grupo: "Claude/GPT (weekly)" sozinha é só "Semanal".
    func title(among quotas: [Quota]) -> String {
        guard let group = Self.group(label), quotas.allSatisfy({ Self.group($0.label) == group }) else { return title }
        return Self.words(Self.ungrouped(label))
    }

    /// "Claude/GPT" em "Claude/GPT (weekly)".
    static func group(_ label: String) -> String? {
        guard label.hasSuffix(")"), let open = label.lastIndex(of: "(") else { return nil }
        return label[..<open].trimmingCharacters(in: .whitespaces)
    }

    /// "weekly" em "Claude/GPT (weekly)".
    static func ungrouped(_ label: String) -> String {
        group(label).map { String(label.dropFirst($0.count)).trimmingCharacters(in: CharacterSet(charactersIn: " ()")) } ?? label
    }

    /// Cota de um pedaço do plano: um modelo, ou as ferramentas.
    static func isPartial(_ label: String) -> Bool {
        ["weekly-opus", "weekly-sonnet", "monthly tools", "completions", "chat", "Monthly code"].contains(label)
    }

    static func span(label: String, cadence: RenewalCadence?) -> Span {
        switch cadence {
        case .weekly: return .week
        case .monthly: return .month
        case nil: break
        }
        let label = label.lowercased()
        if label.contains("5h") { return .session }
        if label.contains("daily") { return .day }
        if label.contains("week") || label.contains("seman") || label == "7d" { return .week }
        return .month
    }

    /// O nome já diz de quanto em quanto tempo ela renova?
    static func saysHowLong(_ label: String) -> Bool { span(label: label, cadence: nil) != .month || ["month", "mensal"].contains { label.lowercased().contains($0) } }

    private static func words(_ label: String) -> String {
        label == "5h" ? "5\u{00a0}h" : WindowLabelCatalog.displayLabel(label).replacingOccurrences(of: "5h", with: "5\u{00a0}h")
    }
}

/// Uma conta como ela aparece na ilha, no menu e nas telas.
struct AccountLane: Equatable, Identifiable {
    enum State: Equatable {
        case fine
        /// Primeira leitura a caminho.
        case waiting
        /// O login caiu; a data é a da última leitura boa.
        case signedOut(since: Date?)
        /// A leitura é de antes e a de agora não veio.
        case stale(since: Date)
        /// Conectada, mas o provedor não informa quanto resta.
        case silent
        case failed
    }

    let id: String
    let name: String
    let kind: AccountKind?
    var plan: String?
    /// A cota longa: da semana ou do mês.
    var long: Quota?
    /// A sessão de 5 h, ou a do dia.
    var short: Quota?
    var others: [Quota] = []
    /// Dinheiro em conta, já escrito.
    var balance: String?
    var state: State = .fine
    /// Quem usa a conta escolheu ver a cota curta primeiro.
    var prefersShort = false

    var mark: ProviderMark { kind.map(ProviderMark.init(kind:)) ?? .attention }
    var main: Quota? { prefersShort ? short ?? long : long ?? short }
    /// Como o Horizonte a vê: numa régua de dias, a cota longa fala pela conta mesmo que a escolhida
    /// seja a sessão.
    var onHorizon: AccountLane {
        var lane = self
        lane.prefersShort = false
        return lane
    }
    var quotas: [Quota] { [long, short].compactMap { $0 } + others }

    func quota(_ label: String?) -> Quota? { label.flatMap { l in quotas.first { $0.label == l } } }

    /// Dá para acreditar no número?
    var isReliable: Bool {
        switch state {
        case .fine: return true
        case .stale: return main?.isAssumed == false
        default: return false
        }
    }

    /// A cota principal acaba antes de renovar.
    var runsOut: Bool { isReliable && main?.course.endsAt != nil }

    /// A sessão acaba antes de voltar, embora a semana aguente.
    var sessionRunsOut: Bool {
        guard isReliable, let short, short != main else { return false }
        return short.course.endsAt != nil
    }

    /// Só saldo: não tem teto, então não tem barra.
    var isBalanceOnly: Bool { main == nil && balance != nil }
}

/// Em que ordem as contas aparecem. É uma só, no app inteiro.
enum AccountSort: String, CaseIterable, Identifiable {
    case mine, endsFirst, leastLeft, renewsFirst

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mine: return L("Minha ordem")
        case .endsFirst: return L("Acaba antes")
        case .leastLeft: return L("Resta menos")
        case .renewsFirst: return L("Renova antes")
        }
    }

    /// `lanes` chega na minha ordem, que também desempata.
    func sorted(_ lanes: [AccountLane]) -> [AccountLane] {
        guard self != .mine else { return lanes }
        let keys = lanes.map(key)
        let order = lanes.indices.sorted { a, b in keys[a] == keys[b] ? a < b : keys[a] < keys[b] }
        return order.map { lanes[$0] }
    }

    private func key(_ lane: AccountLane) -> Double {
        // Sem número não há o que comparar: vai para o fim.
        guard lane.isReliable, let course = lane.main?.course else { return .infinity }
        switch self {
        case .mine: return 0
        // Quem não acaba vem depois, do mais apertado ao mais folgado.
        case .endsFirst: return course.endsAt ?? 1e4 + course.spare
        case .leastLeft: return course.left
        case .renewsFirst: return course.reset ?? 1e6
        }
    }

    /// Põe as contas à vista, na ordem nova, nos lugares que elas já ocupavam entre todas. As
    /// escondidas não saem do lugar.
    static func seat(_ visible: [String], in all: [String]) -> [String] {
        let moving = Set(visible)
        var next = visible.makeIterator()
        return all.map { moving.contains($0) ? next.next() ?? $0 : $0 }
    }
}

// MARK: - Montagem

extension AccountLane {
    /// Menos que isto de uso é cedo para dizer que uma sessão vai acabar.
    static let sessionMinimumUsed = 30.0
    static let sessionMinimumHours = 1.0
    /// A média de um ciclo só vale depois de um dia inteiro dele.
    static let averageMinimumHours = 24.0
    /// Sem leitura há mais que isto, o número é velho.
    static let staleAfter: TimeInterval = 90 * 60

    /// `nil` = a conta não está configurada, e não aparece.
    static func build(
        id: String,
        name: String,
        snapshot: ProviderSnapshot?,
        errorKind: ProviderErrorPresentation?,
        preferredLabel: String?,
        forecast: (String) -> UsageForecast?,
        trail: (String) -> [UsageHistoryPoint],
        now: Date
    ) -> AccountLane? {
        guard errorKind != .notConfigured else { return nil }
        var lane = AccountLane(id: id, name: name, kind: AccountID.kind(of: id), plan: snapshot?.planLabel)
        guard let snapshot else {
            lane.state = errorKind == nil ? .waiting : errorKind == .needsReauth ? .signedOut(since: nil) : .failed
            return lane
        }

        var windows: [(window: QuotaWindow, quota: Quota)] = []
        for window in snapshot.quotas {
            if let quota = quota(window, forecast: forecast(window.label), trail: trail(window.label), now: now) {
                windows.append((window, quota))
            }
        }
        lane.balance = balance(snapshot.quotas)

        let preferred = preferredLabel.flatMap { label in windows.first { $0.window.label == label }?.quota }
        lane.long = preferred.flatMap { $0.span.isShort ? nil : $0 } ?? representative(windows.filter { !$0.quota.span.isShort })
        lane.short = preferred.flatMap { $0.span.isShort ? $0 : nil }
            ?? representative(windows.filter { $0.quota.span.isShort }, near: lane.long)
        lane.prefersShort = preferred?.span.isShort ?? false
        lane.others = windows.map(\.quota).filter { $0.label != lane.long?.label && $0.label != lane.short?.label }

        if errorKind == .needsReauth {
            lane.state = .signedOut(since: snapshot.fetchedAt)
        } else if snapshot.quotas.isEmpty {
            lane.state = .silent
        } else if now.timeIntervalSince(snapshot.fetchedAt) > staleAfter {
            lane.state = .stale(since: snapshot.fetchedAt)
        }
        return lane
    }

    /// A que fala pela conta: a mais apertada entre as gerais. Limite de um modelo só entra quando
    /// não há outra.
    private static func representative(_ windows: [(window: QuotaWindow, quota: Quota)], near long: Quota? = nil) -> Quota? {
        // "Claude/GPT (weekly)" anda com "Claude/GPT (5h)", e não com a do Gemini.
        if let long, let group = Quota.group(long.label), let same = windows.first(where: { Quota.group($0.window.label) == group }) {
            return same.quota
        }
        let general = windows.filter { Quota.group($0.window.label) == nil && !Quota.isPartial($0.window.label) }
        let pool = general.isEmpty ? windows : general
        return pool.map(\.quota).min { a, b in
            if a.course.left != b.course.left { return a.course.left < b.course.left }
            return a.span < b.span
        }
    }

    static func quota(_ window: QuotaWindow, forecast: UsageForecast?, trail: [UsageHistoryPoint], now: Date) -> Quota? {
        guard let used = window.shape.usedPercent, used.isFinite else { return nil }
        let left = 100 - min(max(used, 0), 100)
        let span = span(of: window)
        let cycle = cycleHours(of: window, span: span)
        var points = trail.compactMap { point -> Quota.TrailPoint? in
            let hours = point.date.timeIntervalSince(now) / 3600
            return hours <= 0 ? .init(hours: hours, left: 100 - point.usedPercent) : nil
        }
        guard let resetAt = window.shape.resetAt else {
            return Quota(label: window.label, span: span, course: QuotaCourse(left: left, pace: nil, reset: nil, cycle: cycle),
                         isEstimated: window.shape.isEstimated, trail: points)
        }
        let reset = resetAt.timeIntervalSince(now) / 3600
        guard reset > 0 else {
            // Renovou desde a última leitura. O dia e a semana recomeçam sozinhos; a sessão só volta
            // a contar no próximo uso.
            var next: Double?
            if span != .session { next = reset + cycle * (floor(-reset / cycle) + 1) }
            return Quota(label: window.label, span: span, course: QuotaCourse(left: 100, pace: nil, reset: next, cycle: cycle),
                         isEstimated: window.shape.isEstimated, isAssumed: true, trail: points)
        }
        var course = QuotaCourse(left: left, pace: forecast?.ratePerDay, reset: reset, cycle: cycle)
        let elapsed = cycle - reset, spent = 100 - left
        if elapsed > 0, points.first.map({ $0.hours > -elapsed }) ?? true, !window.shape.isEstimated {
            // Sem leituras lá atrás, sabe-se ao menos que o ciclo começou cheio.
            points.insert(.init(hours: -elapsed, left: 100), at: 0)
        }
        if span.isShort {
            course.tolerance = span == .session ? 1.0 / 6 : 1
            course.pace = elapsed > 0 && (elapsed >= sessionMinimumHours || spent >= sessionMinimumUsed) ? spent / elapsed * 24 : nil
        } else if course.pace == nil, elapsed >= averageMinimumHours, !window.shape.isEstimated {
            // O app acabou de abrir: até haver leituras bastantes, vale a média desde que renovou.
            course.pace = spent / elapsed * 24
        }
        return Quota(label: window.label, span: span, course: course, isEstimated: window.shape.isEstimated, trail: points)
    }

    private static func span(of window: QuotaWindow) -> Quota.Span {
        if window.renewalCadence == nil, case .rollingWindow(_, _, let start, let end) = window.shape, !Quota.saysHowLong(window.label) {
            let hours = end.timeIntervalSince(start) / 3600
            if hours <= 12 { return .session }
            if hours <= 36 { return .day }
            if hours <= 24 * 10 { return .week }
        }
        return Quota.span(label: window.label, cadence: window.renewalCadence)
    }

    private static func cycleHours(of window: QuotaWindow, span: Quota.Span) -> Double {
        if let hours = UsagePace.cycleHours(of: window) { return hours }
        switch span {
        case .session: return 5
        case .day: return 24
        case .week: return 168
        case .month:
            guard let end = window.shape.resetAt, let start = Calendar.current.date(byAdding: .month, value: -1, to: end) else { return 720 }
            return end.timeIntervalSince(start) / 3600
        }
    }

    private static func balance(_ quotas: [QuotaWindow]) -> String? {
        let all = quotas.compactMap { window -> String? in
            guard case .creditBalance(let amount, let currency) = window.shape else { return nil }
            return MoneyText.exact(amount, currency)
        }
        return all.isEmpty ? nil : all.joined(separator: " + ")
    }
}

/// Dinheiro no jeito do idioma do app: "US$ 19,82" ou "$19.82".
enum MoneyText {
    static func exact(_ amount: Decimal, _ currency: String = "USD", language: AppLanguage = .current) -> String {
        number((amount as NSDecimalNumber).doubleValue, digits: 2, currency: currency, language: language)
    }

    /// Sem centavos quando eles já não dizem nada.
    static func short(_ amount: Decimal, _ currency: String = "USD", language: AppLanguage = .current) -> String {
        let value = (amount as NSDecimalNumber).doubleValue
        return number(value, digits: value >= 10 || value == value.rounded() ? 0 : 2, currency: currency, language: language)
    }

    private static func number(_ value: Double, digits: Int, currency: String, language: AppLanguage) -> String {
        let text = NumberText.fixed(value, digits: digits, language: language)
        // Créditos de plano não são dinheiro.
        if currency == "credits" {
            return NumberText.fixed(value.rounded(.down), digits: 0, language: language) + "\u{00a0}" + (language == .portuguese ? "créditos" : "credits")
        }
        switch (currency.uppercased(), language) {
        case ("USD", .english): return "$" + text
        case ("USD", .portuguese): return "US$\u{00a0}" + text
        default: return currency.uppercased() + "\u{00a0}" + text
        }
    }
}

enum NumberText {
    /// Com o separador do idioma, e não o da região: "9,1" em português, "9.1" em inglês.
    static func fixed(_ value: Double, digits: Int, language: AppLanguage = .current) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: language == .portuguese ? "pt_BR" : "en_US")
        f.numberStyle = .decimal
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: value as NSNumber) ?? String(value)
    }

    /// "31%", "9,1%".
    static func percent(_ value: Double, language: AppLanguage = .current) -> String {
        fixed(value, digits: value >= 10 || value < 0.05 ? 0 : 1, language: language) + "%"
    }
}

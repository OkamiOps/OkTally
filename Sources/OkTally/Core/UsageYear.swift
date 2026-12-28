import Foundation

/// Os tokens de um ano, um número por dia e por fonte. O último dia é hoje.
struct UsageYear: Equatable {
    /// Um modelo de uma fonte: "Opus", "Sonnet".
    struct Model: Equatable, Identifiable {
        let name: String
        let days: [Int]
        var id: String { name }
    }

    struct Source: Equatable, Identifiable {
        let id: String
        let name: String
        let days: [Int]
        let models: [Model]
        let cost: AnalyticsCostSummary?
    }

    struct Reading {
        let id: String
        let name: String
        let analytics: TokenAnalytics
        var cost: AnalyticsCostSummary?
    }

    enum Period: CaseIterable {
        case month, quarter, year
    }

    static let length = 365

    /// Só quem usou algum token neste ano, na ordem das contas.
    let sources: [Source]
    let calendar: Calendar
    private let start: Date
    private let totals: [Int]

    init(_ readings: [Reading], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: 1 - Self.length, to: today) ?? today
        var place: [String: Int] = [:]
        for day in 0..<Self.length {
            let c = calendar.dateComponents([.year, .month, .day], from: calendar.date(byAdding: .day, value: day, to: start) ?? start)
            place[String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)] = day
        }
        let sources = readings.compactMap { reading -> Source? in
            var days = [Int](repeating: 0, count: Self.length), models: [String: [Int]] = [:]
            for bucket in reading.analytics.dailyBuckets {
                guard let day = place[bucket.day] else { continue }
                days[day] += max(0, bucket.tokens)
                for detail in bucket.models ?? [] {
                    models[Self.family(detail.modelId), default: [Int](repeating: 0, count: Self.length)][day] += detail.totalTokens
                }
            }
            guard days.contains(where: { $0 > 0 }) else { return nil }
            return Source(id: reading.id, name: reading.name, days: days, models: models.map { Model(name: $0, days: $1) }.sorted { $0.name < $1.name },
                          cost: reading.cost)
        }
        totals = (0..<Self.length).map { day in sources.reduce(0) { $0 + $1.days[day] } }
        self.sources = sources
        self.start = start
        self.calendar = calendar
    }

    /// "claude-opus-4-8-20260401" é "Opus".
    static func family(_ model: String) -> String {
        let known = ["opus", "sonnet", "haiku", "fable"]
        guard let name = known.first(where: { model.lowercased().contains($0) }) else { return model }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    // MARK: - Dias

    var today: Int { Self.length - 1 }
    var whole: Range<Int> { 0..<Self.length }

    func date(_ day: Int) -> Date { calendar.date(byAdding: .day, value: day, to: start) ?? start }

    /// Os dias de uma fonte, ou de todas juntas.
    func days(of id: String? = nil) -> [Int] {
        guard let id else { return totals }
        return sources.first { $0.id == id }?.days ?? [Int](repeating: 0, count: Self.length)
    }

    func tokens(_ span: Range<Int>, of id: String? = nil) -> Int { days(of: id)[span.clamped(to: whole)].reduce(0, +) }

    /// Quanto cada fonte gastou, na ordem delas.
    func each(_ span: Range<Int>) -> [Int] {
        let span = span.clamped(to: whole)
        return sources.map { $0.days[span].reduce(0, +) }
    }

    /// As colunas do gráfico: um dia cada em 30 dias, uma semana cada nos períodos longos.
    func columns(_ period: Period) -> [Range<Int>] {
        switch period {
        case .month: return (Self.length - 30..<Self.length).map { $0..<$0 + 1 }
        case .quarter: return weeks(13)
        case .year: return weeks(Self.length / 7)
        }
    }

    private func weeks(_ count: Int) -> [Range<Int>] {
        (0..<count).map { week in
            let end = Self.length - (count - 1 - week) * 7
            return end - 7..<end
        }
    }

    // MARK: - Calendário

    /// Quantos dias da primeira semana ficaram de fora. A semana começa no domingo.
    var lead: Int { calendar.component(.weekday, from: start) - 1 }
    var weekCount: Int { (Self.length - 1 + lead) / 7 + 1 }

    func cell(_ day: Int) -> (column: Int, row: Int) { ((day + lead) / 7, (day + lead) % 7) }

    func day(column: Int, row: Int) -> Int? {
        guard (0..<7).contains(row), (0..<weekCount).contains(column) else { return nil }
        let day = column * 7 + row - lead
        return whole.contains(day) ? day : nil
    }

    /// Quem mais gastou no dia.
    func leader(_ day: Int) -> Source? {
        sources.max { $0.days[day] < $1.days[day] }.flatMap { $0.days[day] > 0 ? $0 : nil }
    }

    // MARK: - Retratos

    /// Os maiores dias, do maior para o menor.
    func biggest(_ count: Int, of id: String? = nil) -> [Int] {
        let days = days(of: id)
        return days.indices.filter { days[$0] > 0 }.sorted { days[$0] == days[$1] ? $0 < $1 : days[$0] > days[$1] }.prefix(count).map { $0 }
    }

    /// Dias seguidos de uso, até hoje (ou até ontem, se hoje ainda não começou), e o recorde.
    func streak(of id: String? = nil) -> (now: Int, record: Int) {
        let days = days(of: id)
        var record = 0, run = 0
        for tokens in days {
            run = tokens > 0 ? run + 1 : 0
            record = max(record, run)
        }
        let until = (days.last ?? 0) > 0 ? days[...] : days.dropLast()
        return (until.reversed().prefix { $0 > 0 }.count, record)
    }

    /// A média de cada dia da semana, de segunda a domingo.
    func weekdays(_ span: Range<Int>, of id: String? = nil) -> [Double] {
        let days = days(of: id)
        var sum = [Double](repeating: 0, count: 7), count = sum
        for day in span.clamped(to: whole) {
            let weekday = (cell(day).row + 6) % 7
            sum[weekday] += Double(days[day])
            count[weekday] += 1
        }
        return zip(sum, count).map { $1 > 0 ? $0 / $1 : 0 }
    }

    /// Quem mais gastou em cada mês, com os meses seguidos da mesma fonte juntos. Um mês que mal
    /// aparece no período não conta.
    func leaders(_ span: Range<Int>) -> [(name: String, from: Date, to: Date)] {
        var story: [(name: String, from: Date, to: Date)] = []
        var day = span.clamped(to: whole).lowerBound
        let end = span.clamped(to: whole).upperBound
        while day < end {
            let month = calendar.component(.month, from: date(day))
            let next = (day..<end).first { calendar.component(.month, from: date($0)) != month } ?? end
            if next - day >= 15, let most = zip(sources, each(day..<next)).max(by: { $0.1 < $1.1 }), most.1 > 0 {
                if story.last?.name == most.0.name { story[story.count - 1].to = date(day) } else { story.append((most.0.name, date(day), date(day))) }
            }
            day = next
        }
        return story
    }

    /// Quanto de cada modelo no período, do maior para o menor.
    func models(_ span: Range<Int>, of id: String) -> [(name: String, tokens: Int)] {
        let span = span.clamped(to: whole)
        return (sources.first { $0.id == id }?.models ?? [])
            .map { ($0.name, $0.days[span].reduce(0, +)) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
    }
}

extension UsageDetail {
    var totalTokens: Int { promptTokens + completionTokens + (cacheReadTokens ?? 0) + (cacheWriteTokens ?? 0) + (cacheWrite1hTokens ?? 0) }
}

/// Quantidades de tokens por escrito.
enum TokenText {
    /// "76,9 M", "1,1 bi", "812 mil"; em inglês, "76.9M", "1.1B", "812K".
    static func short(_ tokens: Int, language: AppLanguage = .current) -> String {
        let (value, unit) = scaled(tokens)
        let text = number(value, language)
        switch (unit, language) {
        case (.one, _): return "\(tokens)"
        case (.thousand, .portuguese): return text + "\u{00a0}mil"
        case (.million, .portuguese): return text + "\u{00a0}M"
        case (.billion, .portuguese): return text + "\u{00a0}bi"
        case (.thousand, .english): return text + "K"
        case (.million, .english): return text + "M"
        case (.billion, .english): return text + "B"
        }
    }

    /// "2,1 bilhões", "1 milhão", "812 mil"; em inglês, "2.1 billion".
    static func long(_ tokens: Int, language: AppLanguage = .current) -> String {
        let (value, unit) = scaled(tokens)
        let text = number(value, language)
        switch (unit, language) {
        case (.one, _): return "\(tokens)"
        case (.thousand, .portuguese): return text + " mil"
        case (.million, .portuguese): return text + (value < 1.95 ? " milhão" : " milhões")
        case (.billion, .portuguese): return text + (value < 1.95 ? " bilhão" : " bilhões")
        case (.thousand, .english): return text + " thousand"
        case (.million, .english): return text + " million"
        case (.billion, .english): return text + " billion"
        }
    }

    /// Em português, "2 milhões de tokens", mas "812 mil tokens".
    static func takesPreposition(_ tokens: Int) -> Bool { [.million, .billion].contains(scaled(tokens).unit) }

    private enum Unit { case one, thousand, million, billion }

    private static func scaled(_ tokens: Int) -> (value: Double, unit: Unit) {
        let v = Double(tokens)
        // Os cortes são onde o número arredondado passaria de 999.
        if v < 999.5 { return (v, .one) }
        if v < 999.5e3 { return (v / 1e3, .thousand) }
        if v < 999.5e6 { return (v / 1e6, .million) }
        return (v / 1e9, .billion)
    }

    /// Uma casa abaixo de cem, e nenhuma quando ela é zero.
    private static func number(_ value: Double, _ language: AppLanguage) -> String {
        let tenths = (value * 10).rounded() / 10
        return NumberText.fixed(tenths, digits: tenths >= 100 || tenths == tenths.rounded() ? 0 : 1, language: language)
    }
}

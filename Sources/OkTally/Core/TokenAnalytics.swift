// Sources/OkTally/Core/TokenAnalytics.swift
import Foundation

/// Um dia de uso em tokens. `day` é "yyyy-MM-dd" e serve de chave/etiqueta.
struct DailyTokens: Equatable {
    let day: String
    let tokens: Int
    /// O mesmo total separado por modelo, quando a fonte o separa.
    let models: [UsageDetail]?

    init(day: String, tokens: Int, models: [UsageDetail]? = nil) {
        self.day = day
        self.tokens = tokens
        self.models = models
    }
}

enum AnalyticsCostKind: Equatable {
    /// Valor informado pelo próprio provedor ou lido do banco oficial local.
    case metered
    /// Estimativa de equivalência de API calculada por tabela pública de preços.
    case apiEquivalent
    /// Agregação misturando origens diferentes.
    case mixed
}

enum AnalyticsCostPeriod: Equatable {
    case last30Days
    case billingCycle
    case mixed
}

/// Custo associado ao analytics de uma fonte. Não é fatura: quota de assinatura,
/// valor medido pelo provedor e equivalência de API são grandezas diferentes. O `kind`
/// acompanha o número justamente para a UI não vender estimativa como cobrança.
struct AnalyticsCostSummary: Equatable {
    let amountUSD: Decimal
    let kind: AnalyticsCostKind
    let period: AnalyticsCostPeriod

    static func aggregate(_ costs: [AnalyticsCostSummary]) -> AnalyticsCostSummary? {
        guard !costs.isEmpty else { return nil }
        let amount = costs.reduce(Decimal(0)) { $0 + $1.amountUSD }
        let kinds = Set(costs.map { $0.kind })
        let periods = Set(costs.map { $0.period })
        return AnalyticsCostSummary(
            amountUSD: amount,
            kind: kinds.count == 1 ? costs[0].kind : .mixed,
            period: periods.count == 1 ? costs[0].period : .mixed
        )
    }
}

/// Estatísticas de uso em tokens de uma fonte qualquer (API do Codex, JSONL local do
/// Claude Code, banco do OpenCode…). Campos armazenados são opcionais porque só algumas
/// fontes os fornecem prontos; os `effective*` caem para derivações dos próprios baldes,
/// então toda fonte ganha streaks/pico/total de graça.
struct TokenAnalytics: Equatable {
    let lifetimeTokens: Int?
    let peakDailyTokens: Int?
    let currentStreakDays: Int?
    let longestStreakDays: Int?
    let longestRunningTurnSeconds: Int?
    /// Custo conhecido da fonte, com origem e período explícitos. Ausente quando o
    /// provedor não expõe custo e não há base honesta para estimá-lo.
    let cost: AnalyticsCostSummary?
    /// Breakdown por modelo usado para precificar equivalência de API. Os tokens já estão
    /// incluídos nos baldes diários; este campo só adiciona composição.
    let usageDetails: [UsageDetail]?
    /// Ordenado por dia ascendente.
    let dailyBuckets: [DailyTokens]

    init(
        lifetimeTokens: Int? = nil,
        peakDailyTokens: Int? = nil,
        currentStreakDays: Int? = nil,
        longestStreakDays: Int? = nil,
        longestRunningTurnSeconds: Int? = nil,
        cost: AnalyticsCostSummary? = nil,
        usageDetails: [UsageDetail]? = nil,
        dailyBuckets: [DailyTokens]
    ) {
        self.lifetimeTokens = lifetimeTokens
        self.peakDailyTokens = peakDailyTokens
        self.currentStreakDays = currentStreakDays
        self.longestStreakDays = longestStreakDays
        self.longestRunningTurnSeconds = longestRunningTurnSeconds
        self.cost = cost
        self.usageDetails = usageDetails
        self.dailyBuckets = dailyBuckets.sorted { $0.day < $1.day }
    }

    // MARK: - Valores efetivos (armazenado ou derivado dos baldes)

    /// Total da fonte quando ela sabe o lifetime real (Codex); senão a soma do que foi
    /// coletado localmente — um piso honesto, não o histórico completo.
    var effectiveLifetimeTokens: Int? {
        if let lifetimeTokens { return lifetimeTokens }
        let sum = dailyBuckets.reduce(0) { $0 + $1.tokens }
        return sum > 0 ? sum : nil
    }

    var effectivePeakDailyTokens: Int? {
        if let peakDailyTokens { return peakDailyTokens }
        return dailyBuckets.map(\.tokens).max().flatMap { $0 > 0 ? $0 : nil }
    }

    /// Streak atual: dias consecutivos com uso terminando hoje — ou ontem, se hoje ainda
    /// não teve uso (semântica GitHub).
    func effectiveCurrentStreakDays(now: Date = Date()) -> Int? {
        if let currentStreakDays { return currentStreakDays }
        let active = activeDaySet()
        guard !active.isEmpty else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        var cursor = calendar.startOfDay(for: now)
        if !active.contains(Self.dayKey(cursor)) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor),
                  active.contains(Self.dayKey(yesterday)) else { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while active.contains(Self.dayKey(cursor)) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    var effectiveLongestStreakDays: Int? {
        if let longestStreakDays { return longestStreakDays }
        let days = dailyBuckets.filter { $0.tokens > 0 }.compactMap { Self.date(fromDay: $0.day) }.sorted()
        guard !days.isEmpty else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        var longest = 1, current = 1
        for (previous, next) in zip(days, days.dropFirst()) {
            let gap = calendar.dateComponents([.day], from: previous, to: next).day ?? .max
            current = gap == 1 ? current + 1 : 1
            longest = max(longest, current)
        }
        return longest
    }

    // MARK: - Consultas

    func withCost(_ cost: AnalyticsCostSummary) -> TokenAnalytics {
        copy(cost: cost, days: dailyBuckets)
    }

    func withDays(_ days: [DailyTokens]) -> TokenAnalytics {
        copy(cost: cost, days: days)
    }

    private func copy(cost: AnalyticsCostSummary?, days: [DailyTokens]) -> TokenAnalytics {
        TokenAnalytics(
            lifetimeTokens: lifetimeTokens,
            peakDailyTokens: peakDailyTokens,
            currentStreakDays: currentStreakDays,
            longestStreakDays: longestStreakDays,
            longestRunningTurnSeconds: longestRunningTurnSeconds,
            cost: cost,
            usageDetails: usageDetails,
            dailyBuckets: days
        )
    }

    func tokens(onDay day: String) -> Int? {
        dailyBuckets.first { $0.day == day }?.tokens
    }

    func tokensLast30Days(now: Date = Date()) -> Int {
        let first = Calendar(identifier: .gregorian).date(byAdding: .day, value: -29, to: now).map(Self.dayKey) ?? ""
        return dailyBuckets.filter { $0.day >= first }.reduce(0) { $0 + $1.tokens }
    }

    /// Intensidade 0–4 por dia para o heatmap: 0 = sem uso; 1–4 = quartis dos dias com
    /// uso (padrão GitHub contributions).
    ///
    /// Os cortes saem de `ChartHover.quartiles`, e não de uma cópia local: o tooltip do
    /// heatmap descreve o MESMO dia em palavras ("top 25% dos dias"), e duas contas
    /// paralelas acabariam discordando — célula na cor mais forte com texto de quartil
    /// mais fraco.
    func heatLevels() -> [String: Int] {
        let active = dailyBuckets.filter { $0.tokens > 0 }.map(\.tokens)
        guard let quartiles = ChartHover.quartiles(active) else { return [:] }
        var levels: [String: Int] = [:]
        for bucket in dailyBuckets where bucket.tokens > 0 {
            levels[bucket.day] = ChartHover.quartileLevel(tokens: bucket.tokens, quartiles: quartiles)
        }
        return levels
    }

    // MARK: - Agregação

    /// Soma várias fontes num painel só: baldes somados por dia; lifetime = soma dos
    /// efetivos; pico/streaks recalculados sobre os baldes somados (o pico agregado num
    /// mesmo dia pode superar o pico individual de qualquer fonte); tarefa mais longa =
    /// máximo entre as fontes.
    static func aggregate(_ sources: [TokenAnalytics]) -> TokenAnalytics? {
        let nonEmpty = sources.filter { !$0.dailyBuckets.isEmpty || $0.effectiveLifetimeTokens != nil }
        guard !nonEmpty.isEmpty else { return nil }
        var byDay: [String: Int] = [:]
        for source in nonEmpty {
            for bucket in source.dailyBuckets {
                byDay[bucket.day, default: 0] += bucket.tokens
            }
        }
        let buckets = byDay.map { DailyTokens(day: $0.key, tokens: $0.value) }.sorted { $0.day < $1.day }
        let lifetimes = nonEmpty.compactMap(\.effectiveLifetimeTokens)
        let usageDetails = nonEmpty.flatMap { $0.usageDetails ?? [] }
        return TokenAnalytics(
            lifetimeTokens: lifetimes.isEmpty ? nil : lifetimes.reduce(0, +),
            peakDailyTokens: nil,
            currentStreakDays: nil,
            longestStreakDays: nil,
            longestRunningTurnSeconds: nonEmpty.compactMap(\.longestRunningTurnSeconds).max(),
            cost: AnalyticsCostSummary.aggregate(nonEmpty.compactMap(\.cost)),
            usageDetails: usageDetails.isEmpty ? nil : usageDetails,
            dailyBuckets: buckets
        )
    }

    // MARK: - Formatação

    /// "1.2K" / "3.4M" / "2.2B" — escala compacta do painel de referência.
    static func compactTokens(_ value: Int) -> String {
        let v = Double(value)
        let absV = abs(v)
        func trim(_ s: String) -> String {
            s.replacingOccurrences(of: ".0B", with: "B")
                .replacingOccurrences(of: ".0M", with: "M")
                .replacingOccurrences(of: ".0K", with: "K")
        }
        if absV >= 1_000_000_000 { return trim(String(format: "%.1fB", v / 1_000_000_000)) }
        if absV >= 1_000_000 { return trim(String(format: "%.1fM", v / 1_000_000)) }
        if absV >= 1_000 { return trim(String(format: "%.1fK", v / 1_000)) }
        return "\(value)"
    }

    /// Valores de uso medidos pelos provedores podem passar de centenas de dólares;
    /// compactar a fração evita que o chip domine a linha sem esconder a ordem de grandeza.
    static func costLabel(_ cost: AnalyticsCostSummary) -> String {
        let amount = (cost.amountUSD as NSDecimalNumber).doubleValue
        let digits = abs(amount) >= 100 ? 0 : 2
        let number = "$" + String(format: "%.\(digits)f", amount)
        switch cost.kind {
        case .metered: return number
        case .apiEquivalent, .mixed: return "≈" + number
        }
    }

    static func durationLabel(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m \(secs)s" }
        return "\(secs)s"
    }

    // MARK: - Datas

    static func dayKey(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    static func date(fromDay day: String) -> Date? {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.date(from: day)
    }

    private func activeDaySet() -> Set<String> {
        Set(dailyBuckets.filter { $0.tokens > 0 }.map(\.day))
    }
}

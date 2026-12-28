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
}

enum AnalyticsCostPeriod: Equatable {
    case last30Days
    case billingCycle
}

/// Custo associado ao analytics de uma fonte. Não é fatura: quota de assinatura,
/// valor medido pelo provedor e equivalência de API são grandezas diferentes. O `kind`
/// acompanha o número justamente para a UI não vender estimativa como cobrança.
struct AnalyticsCostSummary: Equatable {
    let amountUSD: Decimal
    let kind: AnalyticsCostKind
    let period: AnalyticsCostPeriod
}

/// Os tokens de uma fonte, dia a dia: a API do Codex, as conversas do Claude Code, o banco do
/// OpenCode. O resto (recordes, sequências, totais) sai daqui, em `UsageYear`.
struct TokenAnalytics: Equatable {
    /// Custo conhecido da fonte, com origem e período explícitos. Ausente quando o
    /// provedor não expõe custo e não há base honesta para estimá-lo.
    let cost: AnalyticsCostSummary?
    /// Breakdown por modelo usado para precificar equivalência de API. Os tokens já estão
    /// incluídos nos baldes diários; este campo só adiciona composição.
    let usageDetails: [UsageDetail]?
    /// Ordenado por dia ascendente.
    let dailyBuckets: [DailyTokens]

    init(cost: AnalyticsCostSummary? = nil, usageDetails: [UsageDetail]? = nil, dailyBuckets: [DailyTokens]) {
        self.cost = cost
        self.usageDetails = usageDetails
        self.dailyBuckets = dailyBuckets.sorted { $0.day < $1.day }
    }

    func withCost(_ cost: AnalyticsCostSummary) -> TokenAnalytics {
        TokenAnalytics(cost: cost, usageDetails: usageDetails, dailyBuckets: dailyBuckets)
    }

    func withDays(_ days: [DailyTokens]) -> TokenAnalytics {
        TokenAnalytics(cost: cost, usageDetails: usageDetails, dailyBuckets: days)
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
}

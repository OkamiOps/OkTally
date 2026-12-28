// Sources/OkTally/Notifications/ForecastAlerter.swift
import Foundation
import OkTallyQuotas

/// Avisa que uma cota vai acabar antes de renovar, a tempo de mudar o plano do dia. Os
/// avisos por porcentagem não dizem isso: 70% na véspera da renovação é folga, e na segunda
/// de manhã é problema.
///
/// A regra saiu de repassar 30 dias reais de 9 contas pelo cálculo de previsão. Acabar em até
/// um dia, com metade já gasta, daria cinco avisos, todos em semanas que passaram de 81%. Sem
/// a metade, surgem avisos logo depois da renovação, quando poucas horas de trabalho parecem
/// um ritmo.
@MainActor
final class ForecastAlerter {
    private static let warnedKey = "forecastAlerts.warned"
    private static let notice: TimeInterval = 24 * 3600
    private static let minimumUsedPercent = 50.0
    /// Logo que o app abre, a previsão ainda usa a leitura de antes. A de agora chega em
    /// segundos e pode dizer outra coisa.
    private static let freshFor: TimeInterval = 30 * 60
    /// Quem tem menos que isto de sobra não é uma alternativa.
    private static let minimumSparePercent = 25.0

    private let sender: NotificationSending
    private let defaults: UserDefaults
    private let allows: (_ accountId: String) -> Bool

    init(sender: NotificationSending, defaults: UserDefaults, allows: @escaping (_ accountId: String) -> Bool) {
        self.sender = sender
        self.defaults = defaults
        self.allows = allows
    }

    func consider(_ forecasts: [UsageForecast], accountName: String, report: () -> QuotaReport, now: Date = Date()) async {
        for forecast in forecasts {
            guard allows(forecast.id.providerId), case .slowDown = forecast.state,
                  let lastReading = forecast.samples.last, now.timeIntervalSince(lastReading.date) < Self.freshFor,
                  let endsAt = forecast.exhaustionAt, let renewsAt = forecast.resetAt,
                  endsAt > now, endsAt.timeIntervalSince(now) <= Self.notice,
                  forecast.currentUsedPercent >= Self.minimumUsedPercent,
                  remember(forecast.id, renewsAt: renewsAt, now: now) else { continue }

            let spare = report().accounts.filter { account in
                account.id != forecast.id.providerId && account.leftPercent ?? 0 >= Self.minimumSparePercent
                    && account.windows.allSatisfy { $0.runsOutAt == nil }
            }.prefix(2).map(\.name)
            await sender.send(NoticeWriter(moment: Moment(now: now)).runsOut(forecast.id.providerId, name: accountName, window: forecast.id.windowLabel,
                                                                              endsAt: endsAt, renewsAt: renewsAt, spare: Array(spare)))
        }
    }

    /// Uma vez por renovação, e o app reiniciar não conta. `false` = já avisou desta.
    private func remember(_ id: ForecastWindowID, renewsAt: Date, now: Date) -> Bool {
        var warned = (defaults.dictionary(forKey: Self.warnedKey) as? [String: Date] ?? [:]).filter { $0.value > now }
        let key = "\(id.providerId)\u{1}\(id.windowLabel)"
        // O provedor devolve a mesma renovação com alguns segundos de diferença.
        if let last = warned[key], abs(last.timeIntervalSince(renewsAt)) < 3600 { return false }
        warned[key] = renewsAt
        defaults.set(warned, forKey: Self.warnedKey)
        return true
    }
}

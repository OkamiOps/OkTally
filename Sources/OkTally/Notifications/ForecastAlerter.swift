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
    private let isEnabled: () -> Bool

    init(sender: NotificationSending, defaults: UserDefaults, isEnabled: @escaping () -> Bool) {
        self.sender = sender
        self.defaults = defaults
        self.isEnabled = isEnabled
    }

    func consider(_ forecasts: [UsageForecast], accountName: String, report: () -> QuotaReport, now: Date = Date()) async {
        guard isEnabled() else { return }
        for forecast in forecasts {
            guard case .slowDown = forecast.state,
                  let lastReading = forecast.samples.last, now.timeIntervalSince(lastReading.date) < Self.freshFor,
                  let endsAt = forecast.exhaustionAt, let renewsAt = forecast.resetAt,
                  endsAt > now, endsAt.timeIntervalSince(now) <= Self.notice,
                  forecast.currentUsedPercent >= Self.minimumUsedPercent,
                  remember(forecast.id, renewsAt: renewsAt, now: now) else { continue }

            let window = QuotaSlotLabel.text(providerName: accountName, windowLabel: forecast.id.windowLabel)
            var body = LF("No ritmo das últimas 24 h, acaba %@ e só renova %@.", Self.moment(endsAt, now: now), Self.moment(renewsAt, now: now))
            let spare = report().accounts.filter { account in
                account.id != forecast.id.providerId && account.leftPercent ?? 0 >= Self.minimumSparePercent
                    && account.windows.allSatisfy { $0.runsOutAt == nil }
            }.prefix(2).map { "\($0.name) (\(Int(($0.leftPercent ?? 0).rounded()))%)" }
            if !spare.isEmpty { body += " " + LF("Com mais sobra agora: %@.", spare.joined(separator: ", ")) }
            await sender.send(title: LF("%@ acaba antes de renovar", window), body: body)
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

    /// "hoje às 17:00", "amanhã às 08:00", "sex., 1 de jan. às 16:00".
    private static func moment(_ date: Date, now: Date) -> String {
        let time = ChartHover.timeLabel(date)
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return LF("hoje às %@", time) }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return LF("amanhã às %@", time)
        }
        let formatter = DateFormatter()
        formatter.locale = .app
        formatter.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return LF("%@ às %@", formatter.string(from: date), time)
    }
}

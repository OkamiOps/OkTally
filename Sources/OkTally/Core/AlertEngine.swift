// Sources/OkTally/Core/AlertEngine.swift
import Foundation

struct AlertEngine {
    /// Closures (not values) so Preferences edits take effect on the next evaluation
    /// without rebuilding the engine — it's constructed once at app init.
    private let percentThresholds: () -> [Double]
    private let lowBalanceLimit: () -> Decimal
    /// Este aviso vale para esta conta?
    private let allows: (AlertKind, String) -> Bool

    init(
        percentThresholds: @escaping () -> [Double] = { [0.7, 0.9, 1.0] },
        lowBalanceLimit: @escaping () -> Decimal = { 5 },
        allows: @escaping (AlertKind, String) -> Bool = { _, _ in true }
    ) {
        self.percentThresholds = percentThresholds
        self.lowBalanceLimit = lowBalanceLimit
        self.allows = allows
    }

    func evaluate(
        providerId: String,
        providerDisplayName: String,
        previous: ProviderSnapshot?,
        current: ProviderSnapshot,
        thresholds: [String: [AlertThreshold]]
    ) -> [AlertEvent] {
        var events: [AlertEvent] = []
        for window in current.quotas {
            let previousWindow = previous?.quotas.first { $0.label == window.label }
            let windowThresholds = thresholds[window.label] ?? defaultThresholds(for: window.shape)
            for threshold in windowThresholds {
                if let event = evaluateOne(
                    threshold: threshold,
                    window: window,
                    previousWindow: previousWindow,
                    providerId: providerId,
                    providerDisplayName: providerDisplayName
                ) {
                    events.append(event)
                }
            }
        }
        return events
    }

    private func evaluateOne(
        threshold: AlertThreshold,
        window: QuotaWindow,
        previousWindow: QuotaWindow?,
        providerId: String,
        providerDisplayName: String
    ) -> AlertEvent? {
        switch threshold {
        case .percentage(let pct):
            guard allows(.low, providerId) else { return nil }
            guard let currentPercent = window.shape.usedPercent else { return nil }
            let thresholdPercent = pct * 100
            let previousPercent = previousWindow?.shape.usedPercent
            let wasBelowOrFirstObservation = previousPercent == nil || previousPercent! < thresholdPercent
            guard wasBelowOrFirstObservation, currentPercent >= thresholdPercent else { return nil }
            return AlertEvent(
                providerId: providerId,
                providerDisplayName: providerDisplayName,
                windowLabel: window.label,
                threshold: threshold,
                currentPercent: currentPercent,
                currentRemaining: nil,
                resetAt: window.shape.resetAt,
                isEstimated: window.shape.isEstimated
            )
        case .lowBalance(let limit):
            guard allows(.balance, providerId), case .creditBalance(let remaining, let currency) = window.shape else { return nil }
            // O limite é em dinheiro; créditos de plano não se comparam com ele.
            guard currency != "credits" else { return nil }
            var previousRemaining: Decimal?
            if case .creditBalance(let r, _) = previousWindow?.shape { previousRemaining = r }
            let wasAboveOrFirstObservation = previousRemaining == nil || previousRemaining! >= limit
            guard wasAboveOrFirstObservation, remaining < limit else { return nil }
            return AlertEvent(
                providerId: providerId,
                providerDisplayName: providerDisplayName,
                windowLabel: window.label,
                threshold: threshold,
                currentPercent: nil,
                currentRemaining: remaining,
                resetAt: nil,
                isEstimated: window.shape.isEstimated,
                currency: currency
            )
        }
    }

    func defaultThresholds(for shape: QuotaShape) -> [AlertThreshold] {
        switch shape {
        case .rollingWindow, .periodicCounter, .allotment, .estimated:
            return percentThresholds().map { .percentage($0) }
        case .creditBalance:
            return [.lowBalance(lowBalanceLimit())]
        case .meteredOnly:
            return []
        }
    }
}

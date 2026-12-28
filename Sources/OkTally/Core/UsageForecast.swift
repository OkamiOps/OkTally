// Sources/OkTally/Core/UsageForecast.swift
import Foundation

struct ForecastWindowID: Hashable, Equatable {
    let providerId: String
    let windowLabel: String
}

enum UsageForecastState: Equatable {
    case slowDown
    case onPace
    case canAccelerate
    case noExhaustion
    case collecting(observedHours: Double, sampleCount: Int)
    case unavailable
}

struct UsageForecast: Equatable {
    let id: ForecastWindowID
    let cadence: RenewalCadence?
    let currentUsedPercent: Double
    let samples: [UsageHistoryPoint]
    let ratePerDay: Double?
    let safeRatePerDay: Double?
    let exhaustionAt: Date?
    let resetAt: Date?
    let gap: TimeInterval?
    let state: UsageForecastState
}

/// Pure 24-hour pace calculation for one explicitly renewable quota window. With `usualPerDay`, the
/// hours nobody watched count as an ordinary day (see `UsagePace`).
enum UsageForecastEngine {
    private static let historyWindow: TimeInterval = 24 * 60 * 60
    private static let minimumObservedHours = 3.0
    private static let minimumSampleCount = 6
    private static let minimumConsumedPercent = 0.5
    private static let paceTolerance: TimeInterval = 6 * 60 * 60

    static func forecast(
        providerId: String,
        current: QuotaWindow,
        snapshots: [ProviderSnapshot],
        usualPerDay: Double? = nil,
        now: Date
    ) -> UsageForecast {
        let id = ForecastWindowID(providerId: providerId, windowLabel: current.label)

        guard let eligible = eligible(current: current, now: now) else {
            return unavailable(id: id, current: current)
        }

        let samples = UsageHistory.series(
            providerId: providerId,
            windowLabel: current.label,
            resetAt: eligible.resetAt,
            snapshots: snapshots
        )
        .filter { point in
            point.date >= now.addingTimeInterval(-historyWindow) && point.date <= now
        }

        let earliest = samples.first, latest = samples.last
        let observedHours = earliest.flatMap { first in latest.map { max(0, $0.date.timeIntervalSince(first.date) / 3_600) } } ?? 0
        let consumedPercent = max(0, (latest?.usedPercent ?? 0) - (earliest?.usedPercent ?? 0))
        let ratePerDay: Double
        if let usualPerDay {
            // As horas que faltam para completar um dia de leituras: logo que o app abre, ou que a
            // cota renova, são quase todas.
            ratePerDay = consumedPercent + usualPerDay * max(0, 1 - observedHours / 24)
        } else {
            guard observedHours >= minimumObservedHours, samples.count >= minimumSampleCount else {
                return collecting(
                    id: id,
                    eligible: eligible,
                    samples: samples,
                    observedHours: observedHours
                )
            }
            ratePerDay = consumedPercent / observedHours * 24
        }
        let remainingPercent = max(0, 100 - (latest?.usedPercent ?? eligible.currentUsedPercent))
        let hoursToReset = eligible.resetAt.timeIntervalSince(now) / 3_600
        let safeRatePerDay = remainingPercent / hoursToReset * 24

        guard (usualPerDay == nil ? consumedPercent : ratePerDay) >= minimumConsumedPercent else {
            return UsageForecast(
                id: id,
                cadence: eligible.cadence,
                currentUsedPercent: eligible.currentUsedPercent,
                samples: samples,
                ratePerDay: ratePerDay,
                safeRatePerDay: safeRatePerDay,
                exhaustionAt: nil,
                resetAt: eligible.resetAt,
                gap: nil,
                state: .noExhaustion
            )
        }

        let exhaustionAt = now.addingTimeInterval(remainingPercent / ratePerDay * 86_400)
        let gap = eligible.resetAt.timeIntervalSince(exhaustionAt)

        let state: UsageForecastState
        if gap > paceTolerance {
            state = .slowDown
        } else if gap < -paceTolerance {
            state = .canAccelerate
        } else {
            state = .onPace
        }

        return UsageForecast(
            id: id,
            cadence: eligible.cadence,
            currentUsedPercent: eligible.currentUsedPercent,
            samples: samples,
            ratePerDay: ratePerDay,
            safeRatePerDay: safeRatePerDay,
            exhaustionAt: exhaustionAt,
            resetAt: eligible.resetAt,
            gap: gap,
            state: state
        )
    }

    /// Shared eligibility rule for the AppModel's picker and persisted-history pass.
    /// Keeping it next to the engine prevents the UI from offering a window the engine
    /// will later publish as unavailable.
    static func isEligible(current: QuotaWindow, now: Date) -> Bool {
        eligible(current: current, now: now) != nil
    }

    private static func eligible(current: QuotaWindow, now: Date) -> EligibleWindow? {
        guard let cadence = current.renewalCadence,
              !current.shape.isEstimated,
              let usedPercent = current.shape.usedPercent,
              usedPercent.isFinite,
              let resetAt = current.shape.resetAt,
              resetAt > now else {
            return nil
        }

        return EligibleWindow(
            cadence: cadence,
            currentUsedPercent: min(max(usedPercent, 0), 100),
            resetAt: resetAt
        )
    }

    private static func collecting(
        id: ForecastWindowID,
        eligible: EligibleWindow,
        samples: [UsageHistoryPoint],
        observedHours: Double
    ) -> UsageForecast {
        UsageForecast(
            id: id,
            cadence: eligible.cadence,
            currentUsedPercent: eligible.currentUsedPercent,
            samples: samples,
            ratePerDay: nil,
            safeRatePerDay: nil,
            exhaustionAt: nil,
            resetAt: eligible.resetAt,
            gap: nil,
            state: .collecting(observedHours: observedHours, sampleCount: samples.count)
        )
    }

    private static func unavailable(
        id: ForecastWindowID,
        current: QuotaWindow
    ) -> UsageForecast {
        let currentUsedPercent = current.shape.usedPercent
            .flatMap { $0.isFinite ? min(max($0, 0), 100) : nil }
            ?? 0

        return UsageForecast(
            id: id,
            cadence: current.renewalCadence,
            currentUsedPercent: currentUsedPercent,
            samples: [],
            ratePerDay: nil,
            safeRatePerDay: nil,
            exhaustionAt: nil,
            resetAt: current.shape.resetAt,
            gap: nil,
            state: .unavailable
        )
    }
}

private struct EligibleWindow {
    let cadence: RenewalCadence
    let currentUsedPercent: Double
    let resetAt: Date
}

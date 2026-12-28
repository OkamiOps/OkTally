import Foundation

/// Escreve e manda os avisos que saem de uma leitura.
struct AlertDispatcher {
    let sender: NotificationSending
    /// Como a conta se chama nas telas. Sem isto, o nome que veio no evento.
    var name: (_ accountId: String) -> String? = { _ in nil }

    func dispatch(_ events: [AlertEvent]) async {
        let writer = NoticeWriter(moment: Moment(now: Date()))
        for event in Self.gravest(events) { await sender.send(Self.notice(event, name: name(event.providerId) ?? event.providerDisplayName, writer)) }
    }

    /// Uma leitura que pula vários cortes de uma vez rende um aviso só, o mais grave.
    static func gravest(_ events: [AlertEvent]) -> [AlertEvent] {
        var kept: [AlertEvent] = []
        for event in events {
            if let index = kept.firstIndex(where: { $0.providerId == event.providerId && $0.windowLabel == event.windowLabel }) { kept[index] = event } else { kept.append(event) }
        }
        return kept
    }

    static func notice(_ event: AlertEvent, name: String, _ writer: NoticeWriter) -> Notice {
        if let amount = event.currentRemaining, case .lowBalance(let limit) = event.threshold {
            return writer.lowBalance(event.providerId, name: name, window: event.windowLabel, amount: amount, currency: event.currency ?? "USD", limit: limit)
        }
        return writer.low(event.providerId, name: name, window: event.windowLabel, left: max(0, Int((100 - (event.currentPercent ?? 100)).rounded())),
                          renewsAt: event.resetAt, isEstimated: event.isEstimated)
    }
}

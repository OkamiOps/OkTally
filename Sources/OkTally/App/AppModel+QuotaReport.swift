// Sources/OkTally/App/AppModel+QuotaReport.swift
import Foundation
import OkTallyQuotas

extension AppModel {
    /// As cotas de agora para agentes e scripts (ver `QuotaReport`), sempre em inglês.
    func quotaReport(now: Date = Date()) -> QuotaReport {
        let directory = AccountDirectory(accounts: accounts)
        let reported = orderedProviders.compactMap { provider -> QuotaReport.Account? in
            let id = provider.id
            let snapshot = snapshotsByProvider[id]
            // Sem leitura e sem erro ainda está carregando; não configurada não é conta.
            guard errorKindByProvider[id] != .notConfigured, snapshot != nil || errorKindByProvider[id] != nil else { return nil }
            let quotas = snapshot?.quotas ?? []
            return QuotaReport.Account(
                id: id,
                // O nome curto: apelido ou começo do e-mail. Isto vai parar na conversa de um
                // agente, e o e-mail inteiro não tem por que ir junto.
                name: directory.compactName(for: id, baseName: AccountLabel.baseName(of: provider)),
                plan: snapshot?.planLabel,
                windows: quotas.compactMap { reportWindow($0, providerId: id) },
                balance: Self.reportBalance(quotas),
                updatedAt: snapshot?.fetchedAt,
                problem: quotas.isEmpty ? Self.reportProblem(errorKindByProvider[id]) : nil
            )
        }
        return QuotaReport(generatedAt: now, accounts: reported)
    }

    private func reportWindow(_ window: QuotaWindow, providerId: String) -> QuotaReport.Window? {
        if case .creditBalance = window.shape { return nil }
        var name = WindowLabelCatalog.displayLabel(window.label, in: .english)
        if case .meteredOnly(let cost) = window.shape { name += " \(Self.money(cost, "USD")) used" }
        let forecast = forecastsByWindow[ForecastWindowID(providerId: providerId, windowLabel: window.label)]
        return QuotaReport.Window(
            name: name,
            leftPercent: window.shape.usedPercent.map { max(0, 100 - $0) },
            renewsAt: window.shape.resetAt,
            runsOutAt: forecast.flatMap { if case .slowDown = $0.state { $0.exhaustionAt } else { nil } },
            isEstimate: window.shape.isEstimated
        )
    }

    private static func reportBalance(_ quotas: [QuotaWindow]) -> String? {
        let balances = quotas.compactMap { window -> String? in
            guard case .creditBalance(let remaining, let currency) = window.shape else { return nil }
            return money(remaining, currency)
        }
        return balances.isEmpty ? nil : balances.joined(separator: " + ")
    }

    private static func money(_ amount: Decimal, _ currency: String) -> String {
        let number = String(format: "%.2f", (amount as NSDecimalNumber).doubleValue)
        return currency == "USD" ? "$\(number)" : "\(number) \(currency)"
    }

    private static func reportProblem(_ kind: ProviderErrorPresentation?) -> String {
        switch kind {
        case .needsReauth: return "signed out, connect it again in OkTally"
        case .dependencyUnavailable: return "the app it reads from is closed or signed out"
        case .error: return "the last reading failed"
        case .notConfigured, nil: return "connected, but it does not report usage"
        }
    }

    // MARK: - O arquivo

    /// Grava depois de cada leitura. As contas respondem em rajada na abertura; um segundo
    /// junta tudo numa gravação só.
    func publishQuotaReport() {
        guard let file = quotaReportFile, quotaReportTask == nil else { return }
        quotaReportTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self else { return }
            quotaReportTask = nil
            let report = quotaReport()
            await Task.detached(priority: .utility) { try? report.encoded().write(to: file, options: .atomic) }.value
        }
    }
}

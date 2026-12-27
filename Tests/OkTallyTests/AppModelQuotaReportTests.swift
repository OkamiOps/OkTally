import XCTest
import OkTallyQuotas
@testable import OkTally

@MainActor
final class AppModelQuotaReportTests: XCTestCase {
    private let now = Date()
    private func fake(_ id: String, _ name: String, _ quotas: [QuotaWindow]? = nil, error: Error? = nil) -> FakeUsageProvider {
        let provider = FakeUsageProvider(id: id, displayName: name)
        provider.snapshotToReturn = quotas.map { ProviderSnapshot(providerId: id, fetchedAt: now, quotas: $0, usageDetail: nil, planLabel: "Max") }
        provider.errorToThrow = error
        provider.isAuthenticatedResult = quotas != nil || error != nil
        return provider
    }

    private func model(_ providers: [UsageProvider], defaults: UserDefaults = .forTest()) async -> AppModel {
        let model = AppModel.forTest(providers: providers, defaults: defaults)
        await model.refreshNow()
        let expected = providers.count
        for _ in 0..<500 where model.snapshotsByProvider.count + model.errorsByProvider.count < expected { await Task.yield() }
        return model
    }

    func test_report_hasEveryConnectedAccount_inEnglish() async throws {
        let renews = now.addingTimeInterval(86400)
        let model = await model([
            fake("codex", "Codex", [QuotaWindow(label: "semanal", shape: .periodicCounter(used: 12, limit: 100, resetAt: renews), renewalCadence: .weekly)]),
            fake("cursor", "Cursor", [QuotaWindow(label: "balance", shape: .creditBalance(remaining: 12.4, currency: "USD"))]),
            fake("copilot", "GitHub Copilot"),
        ])
        AppLanguage.current = .portuguese
        defer { AppLanguage.current = .automatic() }

        let report = model.quotaReport(now: now)

        XCTAssertEqual(report.accounts.map(\.name), ["Codex", "Cursor"], "quem nunca foi configurado não é conta")
        let codex = try XCTUnwrap(report.accounts.first)
        XCTAssertEqual(codex.windows, [.init(name: "Weekly", leftPercent: 88, renewsAt: renews, runsOutAt: nil, isEstimate: false)])
        XCTAssertEqual(codex.plan, "Max")
        XCTAssertEqual(report.accounts.last?.balance, "$12.40")
    }

    func test_report_saysWhyAnAccountHasNoData() async {
        let model = await model([fake("claude", "Claude Code", error: OAuthError.noRefreshToken)])

        XCTAssertEqual(model.quotaReport(now: now).accounts.first?.problem, "signed out, connect it again in OkTally")
    }

    /// O texto vai parar na conversa de um agente: o e-mail inteiro não tem por que ir junto.
    func test_report_doesNotCarryWholeEmails() async throws {
        let defaults = UserDefaults.forTest()
        PreferencesStore(store: defaults).accounts = [
            AccountInstance(id: "codex", kind: .codex, email: "ana@exemplo.com"),
            AccountInstance(id: "codex#abc123", kind: .codex, email: "bia@exemplo.com"),
        ]
        let weekly = [QuotaWindow(label: "weekly", shape: .periodicCounter(used: 12, limit: 100, resetAt: now.addingTimeInterval(86400)))]
        let model = await model([
            LabeledProvider(base: fake("codex", "Codex", weekly)) { "Codex · ana@exemplo.com" },
            LabeledProvider(base: fake("codex#abc123", "Codex", weekly)) { "Codex · bia@exemplo.com" },
        ], defaults: defaults)

        let text = model.quotaReport(now: now).text(now: now)

        XCTAssertTrue(text.contains("ana"))
        XCTAssertFalse(text.contains("@"), text)
    }

    func test_file_followsEveryReading() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        let codex = fake("codex", "Codex", [QuotaWindow(label: "weekly", shape: .periodicCounter(used: 12, limit: 100, resetAt: now.addingTimeInterval(86400)))])
        let model = AppModel.forTest(providers: [codex])
        model.quotaReportFile = file

        await model.refreshNow()

        for _ in 0..<600 where !FileManager.default.fileExists(atPath: file.path) { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(try QuotaReport(data: Data(contentsOf: file)).accounts.first?.leftPercent, 88)
    }

    // MARK: - O aviso de que vai acabar

    func test_forecastReachesTheAlerter_once() async throws {
        actor Inbox: NotificationSending {
            private(set) var titles: [String] = []
            func send(title: String, body: String) async { titles.append(title) }
        }
        let inbox = Inbox()
        let storage = try SQLiteStorage(path: ":memory:")
        // 60% gastos em 10 h, seis dias antes de renovar: acaba em menos de 7 h.
        for step in 0...10 {
            try storage.save(ProviderSnapshot(providerId: "claude", fetchedAt: now.addingTimeInterval(Double(step - 10) * 3600), quotas: [
                QuotaWindow(label: "weekly", shape: .periodicCounter(used: Double(step) * 6, limit: 100, resetAt: now.addingTimeInterval(6 * 86400)),
                            renewalCadence: .weekly)
            ], usageDetail: nil))
        }
        let model = AppModel.forTest(providers: [fake("claude", "Claude Code")], storage: storage)
        model.forecastAlerter = ForecastAlerter(sender: inbox, defaults: .forTest(), isEnabled: { true })

        await model.recomputeForecasts(providerId: "claude", now: now)
        await model.recomputeForecasts(providerId: "claude", now: now)

        let titles = await inbox.titles
        XCTAssertEqual(titles.count, 1)
        XCTAssertNotNil(model.quotaReport(now: now).accounts.first?.windows.first?.runsOutAt)
    }
}

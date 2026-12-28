import AppKit
import SwiftUI
@testable import OkTally

/// As contas do desenho aprovado, para renders e para o README: nada aqui é de ninguém.
@MainActor
enum DemoData {
    /// Quarta, 25 de novembro, 14h20, na hora do Mac.
    static let now: Date = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 14, minute: 20))!

    struct Account {
        let kind: AccountKind
        var suffix: String?
        var nickname: String?
        var email: String?
        var plan: String?
        /// Quanto resta, quanto se gasta por dia, em quantas horas renova.
        let left: Double
        let pace: Double
        let reset: Double
        var monthly = false
        var session: (left: Double, reset: Double)?

        var id: String { suffix.map { AccountID.make(kind: kind, suffix: $0) } ?? kind.rawValue }
        var cycle: Double { monthly ? 720 : 168 }
        var label: String { monthly ? "mensal" : "weekly" }
    }

    static let accounts: [Account] = [
        .init(kind: .claude, email: "pessoal@exemplo.com", plan: "Max", left: 47, pace: 34.4, reset: 41, session: (78, 2.68)),
        .init(kind: .codex, nickname: "Pessoal", email: "pessoal@exemplo.com", plan: "Pro", left: 86, pace: 9.1, reset: 126, session: (92, 3.17)),
        .init(kind: .codex, suffix: "aaaaaa", nickname: "Trabalho", email: "time@exemplo.com", plan: "Business", left: 64, pace: 18, reset: 51, session: (12, 1.08)),
        .init(kind: .supergrok, email: "pessoal@exemplo.com", plan: "Individual", left: 91, pace: 13, reset: 92),
        .init(kind: .grokbot, plan: "Pro", left: 75, pace: 20, reset: 62),
        .init(kind: .kiro, email: "time@exemplo.com", plan: "Pro", left: 58, pace: 4.6, reset: 288, monthly: true),
        .init(kind: .cursor, email: "pessoal@exemplo.com", plan: "Pro", left: 26, pace: 36, reset: 15.4, monthly: true),
        .init(kind: .antigravity, email: "pessoal@exemplo.com", plan: "Pro", left: 82, pace: 6, reset: 146, session: (96, 4.2)),
        .init(kind: .devin, email: "time@exemplo.com", plan: "Team", left: 52, pace: 31.2, reset: 81)
    ]

    struct Provider: UsageProvider {
        let id: String
        let displayName: String
        let authMethod = AuthMethod.oauthSession
        let refreshInterval: TimeInterval = 300
        /// Contas com o login caído respondem isto quando lidas.
        var error: Error = URLError(.notConnectedToInternet)
        func isAuthenticated() async -> Bool { true }
        func fetchSnapshot() async throws -> ProviderSnapshot { throw error }
    }

    /// Quanto do dia se gasta em cada hora: dorme de madrugada, trabalha à tarde.
    private static func weight(_ hour: Int) -> Double { hour < 8 ? 0.06 : hour < 12 ? 0.9 : hour < 14 ? 0.45 : hour < 19 ? 1.25 : 0.7 }

    /// O que resta `hours` antes de agora.
    static func left(_ account: Account, hoursAgo: Double) -> Double {
        let calendar = Calendar.current, nowHour = calendar.component(.hour, from: now)
        func w(_ h: Int) -> Double { weight(((nowHour - h - 1) % 24 + 24) % 24) }
        let total = (0..<24).reduce(0) { $0 + w($1) }
        var spent = 0.0
        for h in 0..<Int(hoursAgo.rounded(.up)) { spent += w(h) / total * account.pace * min(1, hoursAgo - Double(h)) }
        return min(100, account.left + spent)
    }

    static func snapshot(_ account: Account, hoursAgo: Double = 0) -> ProviderSnapshot {
        let date = now.addingTimeInterval(-hoursAgo * 3600)
        func window(_ label: String, _ left: Double, _ reset: Double, _ cycle: Double, _ cadence: RenewalCadence?) -> QuotaWindow {
            let end = now.addingTimeInterval(reset * 3600)
            return QuotaWindow(label: label, shape: .rollingWindow(used: 100 - left, limit: 100, windowStart: end.addingTimeInterval(-cycle * 3600), resetAt: end),
                               renewalCadence: cadence)
        }
        var quotas = [window(account.label, left(account, hoursAgo: hoursAgo), account.reset, account.cycle, account.monthly ? .monthly : .weekly)]
        if let session = account.session {
            let elapsed = 5 - session.reset, spent = 100 - session.left
            quotas.insert(window("5h", hoursAgo >= elapsed ? 100 : 100 - spent * (1 - hoursAgo / elapsed), session.reset, 5, nil), at: 0)
        }
        return ProviderSnapshot(providerId: account.id, fetchedAt: date, quotas: quotas, usageDetail: nil, planLabel: account.plan)
    }

    /// Milhões de tokens por dia, do ano que termina em `now`. Números inventados.
    static func tokens() throws -> [String: TokenAnalytics] {
        let url = Bundle.module.url(forResource: "demo-year", withExtension: "json", subdirectory: "Fixtures")!
        let year = try JSONDecoder().decode([String: [Double]].self, from: Data(contentsOf: url)), calendar = Calendar.current
        let costs: [String: (Decimal, AnalyticsCostPeriod)] = ["claude": (118, .last30Days), "cursor": (87, .billingCycle), "opencode": (12, .last30Days)]
        return year.mapValues { $0 }.reduce(into: [:]) { all, source in
            let buckets = source.value.enumerated().map { index, millions in
                let tokens = Int(millions * 1e6), day = TokenAnalytics.dayKey(calendar.date(byAdding: .day, value: index + 1 - source.value.count, to: now)!)
                func model(_ id: String, _ share: Double) -> UsageDetail { UsageDetail(modelId: id, promptTokens: Int(Double(tokens) * share), completionTokens: 0) }
                return DailyTokens(day: day, tokens: tokens, models: source.key == "claude" ? [model("claude-opus-5-1", 0.62), model("claude-sonnet-5-1", 0.29), model("claude-haiku-5-1", 0.09)] : nil)
            }
            all[source.key] = TokenAnalytics(cost: costs[source.key].map { AnalyticsCostSummary(amountUSD: $0.0, kind: .apiEquivalent, period: $0.1) }, dailyBuckets: buckets)
        }
    }

    /// - Parameter broken: contas com o login caído.
    static func model(_ accounts: [Account]? = nil, defaults: UserDefaults = .forTest(), tokens: Bool = false, broken: Set<String> = []) async throws -> AppModel {
        let accounts = accounts ?? DemoData.accounts, storage = try SQLiteStorage(path: ":memory:"), store = PreferencesStore(store: defaults)
        store.language = AppLanguage(rawValue: ProcessInfo.processInfo.environment["OKT_LANG"] ?? "pt") ?? .portuguese
        let english = store.language == .english ? ["Pessoal": "Personal", "Trabalho": "Work"] : [:]
        store.accounts = accounts.filter { $0.kind != .grokbot }.map { account in
            AccountInstance(id: account.id, kind: account.kind, nickname: account.nickname.map { english[$0] ?? $0 },
                            email: english.isEmpty ? account.email : account.email?.replacingOccurrences(of: "pessoal@exemplo", with: "me@example").replacingOccurrences(of: "time@exemplo", with: "team@example"))
        }
        store.providerOrder = accounts.map(\.id)
        store.islandSetup = SurfaceSetup(picks: accounts.prefix(2).map(\.id), look: .bars)
        for account in accounts {
            for quarter in stride(from: 47 * 2, through: 0, by: -1) { try storage.save(snapshot(account, hoursAgo: Double(quarter) / 2 + 1.0 / 60)) }
        }
        var providers = accounts.map { account in
            Provider(id: account.id, displayName: account.kind.shortName, error: broken.contains(account.id) ? ProviderAPIError.rejectedCredential(account.kind.shortName) : URLError(.notConnectedToInternet))
        }
        if tokens {
            // Só tokens: sem cota, não aparece no menu.
            providers.append(Provider(id: "opencode", displayName: "OpenCode"))
            store.accounts.append(AccountInstance(id: "opencode", kind: .opencode))
            store.popoverHiddenProviders = ["opencode"]
        }
        let model = AppModel.forTest(providers: providers, storage: storage, defaults: defaults)
        if tokens {
            for (id, analytics) in try self.tokens() { model.analyticsLoaders[id] = { analytics } }
            await model.loadAllAnalyticsIfStale()
        }
        // O modelo calcula as previsões ao nascer, com a hora de verdade: deixa terminar antes.
        try await Task.sleep(for: .milliseconds(250))
        var trails: [ForecastWindowID: [UsageHistoryPoint]] = [:]
        for account in accounts {
            await model.recomputeForecasts(providerId: account.id, now: now)
            for snapshot in try storage.snapshots(providerId: account.id, since: now.addingTimeInterval(-72 * 3600)) { AppModel.append(snapshot, to: &trails) }
        }
        model.trails = trails
        for id in broken { model.readNow(id) }
        if !broken.isEmpty { try await Task.sleep(for: .milliseconds(200)) }
        return model
    }
}

/// Fotografa uma view numa janela fora da tela.
@MainActor
enum Snapshot {
    /// - Parameter click: um clique antes da foto, contado do canto de cima, para o que só se vê depois dele.
    static func png(_ view: some View, size: CGSize, dark: Bool = true, scale: Double = 2, settle: Double = 0.9, click: CGPoint? = nil) throws -> Data {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).environment(\.colorScheme, dark ? .dark : .light))
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(x: -20000, y: -20000, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.pinStaticRenderColorSpace()
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        if let click {
            window.click(at: CGPoint(x: click.x, y: size.height - click.y))
            RunLoop.main.run(until: Date().addingTimeInterval(settle))
        }
        host.layoutSubtreeIfNeeded()
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int((size.width * scale).rounded()), pixelsHigh: Int((size.height * scale).rounded()), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        // A janela desenha em Generic RGB (ver `pinStaticRenderColorSpace`); o arquivo sai em sRGB.
        return (rep.converting(to: .sRGB, renderingIntent: .default) ?? rep).representation(using: .png, properties: [:])!
    }
}

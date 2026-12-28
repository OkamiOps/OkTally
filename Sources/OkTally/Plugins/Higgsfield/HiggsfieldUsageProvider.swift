import Foundation

/// O ciclo de créditos do plano, deduzido do extrato da conta.
struct HiggsfieldCycle: Equatable {
    /// Créditos recebidos no ciclo (recarga do plano + compras avulsas depois dela).
    let limit: Double
    let resetAt: Date

    /// O `balance` só informa o que resta; o total e a data vêm da recarga do plano, que
    /// o extrato registra como `grant` "Subscription Credits". `nil` = conta sem recarga
    /// de assinatura (plano grátis), que então só tem saldo.
    init?(transactions: [HiggsfieldTransaction]) {
        let grants = transactions
            .filter { $0.action == "grant" && $0.credits > 0 }
            .compactMap { item in Self.date(item.created_at).map { (item: item, date: $0) } }
            .sorted { $0.date > $1.date }
        let renewals = grants.filter { Self.isRenewal($0.item) }
        guard let current = renewals.first else { return nil }
        let extras = grants.filter { $0.date > current.date && !Self.isRenewal($0.item) }
        limit = current.item.credits + extras.reduce(0) { $0 + $1.item.credits }
        resetAt = Self.nextReset(after: current.date, previous: renewals.dropFirst().first?.date)
    }

    static func isRenewal(_ item: HiggsfieldTransaction) -> Bool {
        item.action == "grant" && item.credits > 0
            && item.display_name?.caseInsensitiveCompare("Subscription Credits") == .orderedSame
    }

    /// Observado numa conta anual (dez/2026): a recarga vem a cada 30 dias corridos, não
    /// no dia do mês em que o plano foi assinado. Um intervalo de 28, 29 ou 31 dias só
    /// acontece em ciclo de mês-calendário; qualquer outro (upgrade no meio do ciclo) não
    /// diz nada, e vale o de 30.
    static func nextReset(after current: Date, previous: Date?) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let days = previous.map { Int((current.timeIntervalSince($0) / 86_400).rounded()) }
        if let days, [28, 29, 31].contains(days), let next = calendar.date(byAdding: .month, value: 1, to: current) {
            return next
        }
        return current.addingTimeInterval(30 * 86_400)
    }

    static func date(_ raw: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: raw) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: raw)
    }
}

/// Créditos mensais do plano do Higgsfield, lidos pelo servidor MCP oficial.
final class HiggsfieldUsageProvider: UsageProvider {
    let id: String
    let displayName = "Higgsfield"
    let authMethod: AuthMethod = .oauthSession
    let refreshInterval: TimeInterval = 600

    /// O extrato só é relido de tempos em tempos: num mês cheio ele tem muitas páginas, e
    /// o ciclo quase nunca muda entre duas leituras do saldo.
    static let cycleLifetime: TimeInterval = 6 * 3600
    static let maxPages = 15

    private actor CycleCache {
        private var entry: (key: String, cycle: HiggsfieldCycle, fetchedAt: Date)?
        func cycle(key: String, credits: Double, now: Date) -> HiggsfieldCycle? {
            guard let entry, entry.key == key, now < entry.cycle.resetAt, credits <= entry.cycle.limit,
                  now.timeIntervalSince(entry.fetchedAt) < HiggsfieldUsageProvider.cycleLifetime else { return nil }
            return entry.cycle
        }
        func store(_ cycle: HiggsfieldCycle, key: String, now: Date) { entry = (key, cycle, now) }
    }

    private let oauthManager: OAuthManaging
    private let tokenStore: TokenStoring
    private let client: HiggsfieldFetching
    private let now: () -> Date
    private let cache = CycleCache()

    init(instanceId: String = HiggsfieldOAuth.providerId, oauthManager: OAuthManaging, tokenStore: TokenStoring,
         client: HiggsfieldFetching = HiggsfieldMCPClient(), now: @escaping () -> Date = Date.init) {
        id = instanceId
        self.oauthManager = oauthManager
        self.tokenStore = tokenStore
        self.client = client
        self.now = now
    }

    func isAuthenticated() async -> Bool { tokenStore.load(providerId: id) != nil }

    func fetchSnapshot() async throws -> ProviderSnapshot {
        guard let clientId = tokenStore.load(providerId: id)?.extra[HiggsfieldOAuth.clientIdKey] else {
            throw OAuthError.noRefreshToken
        }
        let accessToken = try await oauthManager.validAccessToken(
            providerId: id, config: HiggsfieldOAuth.config(instanceId: id, clientId: clientId)
        )
        let balance = try await client.balance(accessToken: accessToken)
        guard balance.credits.isFinite, balance.credits >= 0 else { throw ProviderAPIError.malformedResponse(displayName) }

        // O client id nasce a cada login, então também separa o ciclo de uma conta do de
        // outra que entre no lugar dela.
        var cycle = await cache.cycle(key: clientId, credits: balance.credits, now: now())
        if cycle == nil {
            cycle = HiggsfieldCycle(transactions: try await recentTransactions(accessToken: accessToken))
            if let cycle { await cache.store(cycle, key: clientId, now: now()) }
        }

        let window: QuotaWindow
        if let cycle {
            // Sobra de compra avulsa de ciclos anteriores pode deixar o saldo acima do total.
            let limit = max(cycle.limit, balance.credits)
            window = QuotaWindow(
                label: "monthly",
                shape: .periodicCounter(used: limit - balance.credits, limit: limit, resetAt: cycle.resetAt),
                renewalCadence: .monthly
            )
        } else {
            window = QuotaWindow(label: "balance",
                                 shape: .creditBalance(remaining: Decimal(balance.credits), currency: "credits"))
        }
        return ProviderSnapshot(providerId: id, fetchedAt: now(), quotas: [window], usageDetail: nil,
                                planLabel: balance.subscription_plan_type?.capitalized)
    }

    /// Lê o extrato, do mais novo para o mais antigo, até achar duas recargas do plano: a
    /// atual dá o total, e a distância entre as duas dá o tamanho do ciclo.
    private func recentTransactions(accessToken: String) async throws -> [HiggsfieldTransaction] {
        var items: [HiggsfieldTransaction] = []
        var cursor: Int?
        for _ in 0..<Self.maxPages {
            let page = try await client.transactions(accessToken: accessToken, cursor: cursor)
            items += page.items
            guard items.filter(HiggsfieldCycle.isRenewal).count < 2,
                  let next = page.next_cursor, next != cursor else { break }
            cursor = next
        }
        return items
    }
}

import Foundation

/// Qualquer serviço que fale o protocolo da OpenAI ou o da Anthropic. Nenhum dos dois protocolos
/// tem consulta de saldo: gasto e limite só aparecem nos gateways que os informam à própria chave
/// (LiteLLM e a família One API / New API). Nada aqui gera texto nem gasta tokens.
final class CompatibleAPIUsageProvider: UsageProvider {
    enum Dialect: String { case openAI = "OpenAI", anthropic = "Anthropic" }

    let id: String
    let displayName = L("API compatível")
    let authMethod: AuthMethod = .apiKey
    let refreshInterval: TimeInterval = 900
    private let apiKeyProvider: () -> String?
    private let session: URLSession

    init(instanceId: String = AccountKind.compatible.rawValue, apiKeyProvider: @escaping () -> String?, session: URLSession = .shared) {
        id = instanceId
        self.apiKeyProvider = apiKeyProvider
        self.session = session
    }

    func isAuthenticated() async -> Bool { !(apiKeyProvider() ?? "").isEmpty }

    func fetchSnapshot() async throws -> ProviderSnapshot {
        guard let stored = apiKeyProvider(), let key = TwoPartKey(stored: stored).complete else {
            throw ProviderAPIError.missingCredential(displayName)
        }
        guard let base = Self.baseURL(key.first) else { throw CompatibleAPIError.invalidAddress }
        let dialect = try await dialect(base: base, key: key.second)
        let quota = dialect == .openAI ? await gatewayQuota(root: Self.root(of: base), key: key.second) : nil
        try Task.checkCancellation()
        guard apiKeyProvider() == stored else { throw CancellationError() }
        return ProviderSnapshot(
            providerId: id, fetchedAt: Date(), quotas: quota.map { [$0] } ?? [], usageDetail: nil,
            connectionNote: quota == nil
                ? LF("Conexão validada em %@, no protocolo da %@. O serviço não informa gasto nem limite por esta chave.", base.host() ?? "", dialect.rawValue)
                : nil
        )
    }

    // MARK: - Endereço

    /// `http` só vale dentro da própria máquina: fora dela a chave viajaria aberta.
    static func baseURL(_ text: String) -> URL? {
        guard var parts = URLComponents(string: text), let host = parts.host, !host.isEmpty, parts.user == nil else { return nil }
        guard parts.scheme == "https" || (parts.scheme == "http" && ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host)) else { return nil }
        parts.query = nil
        parts.fragment = nil
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        // Quem cola o endereço da rota inteira quer dizer a base dela.
        for route in ["/chat/completions", "/messages", "/responses", "/models"] where parts.path.hasSuffix(route) {
            parts.path.removeLast(route.count)
            break
        }
        return parts.url
    }

    /// A base sem o `/v1` do fim.
    static func root(of base: URL) -> URL { base.lastPathComponent == "v1" ? base.deletingLastPathComponent() : base }

    static func looksAnthropic(_ base: URL) -> Bool { base.absoluteString.lowercased().contains("anthropic") }

    // MARK: - Protocolo

    private enum Probe { case accepted, rejected, absent(Int?) }

    private func dialect(base: URL, key: String) async throws -> Dialect {
        var rejected = false, status: Int?
        for dialect in Self.looksAnthropic(base) ? [Dialect.anthropic, .openAI] : [.openAI, .anthropic] {
            switch try await dialect == .openAI ? probeOpenAI(base, key) : probeAnthropic(base, key) {
            case .accepted: return dialect
            case .rejected: rejected = true
            case .absent(let code): status = status ?? code
            }
        }
        if rejected { throw ProviderAPIError.rejectedCredential(displayName) }
        throw ProviderAPIError.response(displayName, status)
    }

    private func probeOpenAI(_ base: URL, _ key: String) async throws -> Probe {
        var last: Int?
        // A base pode já trazer a versão ("/v1", "/api/paas/v4") ou não.
        for url in [base.appending(path: "models"), Self.root(of: base).appending(path: "v1/models")] {
            let (data, status) = try await send(url, ["Authorization": "Bearer \(key)"])
            if status == 401 || status == 403 { return .rejected }
            if status == 200, Self.isCatalog(data) { return .accepted }
            last = last ?? status
        }
        return .absent(last)
    }

    private func probeAnthropic(_ base: URL, _ key: String) async throws -> Probe {
        let root = Self.root(of: base), headers = ["x-api-key": key, "anthropic-version": "2023-06-01"]
        let (data, status) = try await send(root.appending(path: "v1/models"), headers)
        if status == 401 || status == 403 { return .rejected }
        if status == 200, Self.isCatalog(data) { return .accepted }
        // Nem todos têm catálogo (o da Alibaba não tem). Um pedido vazio passa pela chave e é
        // recusado pelo conteúdo, antes de qualquer modelo rodar.
        let (reply, code) = try await send(root.appending(path: "v1/messages"), headers, body: Data("{}".utf8))
        if code == 401 || code == 403 { return .rejected }
        return (code == 400 || code == 422) && Self.isJSON(reply) ? .accepted : .absent(status)
    }

    private static func isJSON(_ data: Data) -> Bool { (try? JSONSerialization.jsonObject(with: data)) is [String: Any] }

    private static func isCatalog(_ data: Data) -> Bool {
        ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["data"] is [Any]
    }

    // MARK: - Gasto e limite

    private func gatewayQuota(root: URL, key: String) async -> QuotaWindow? {
        let headers = ["Authorization": "Bearer \(key)"]
        if let data = await body(root.appending(path: "key/info"), headers), let quota = Self.liteLLMQuota(data) { return quota }
        let billing = root.appending(path: "v1/dashboard/billing")
        guard let plan = await body(billing.appending(path: "subscription"), headers),
              let usage = await body(billing.appending(path: "usage"), headers) else { return nil }
        return Self.oneAPIQuota(subscription: plan, usage: usage)
    }

    private func body(_ url: URL, _ headers: [String: String]) async -> Data? {
        guard let reply = try? await send(url, headers), reply.1 == 200 else { return nil }
        return reply.0
    }

    /// https://docs.litellm.ai/docs/proxy/virtual_keys
    static func liteLLMQuota(_ data: Data) -> QuotaWindow? {
        struct Reply: Decodable {
            struct Info: Decodable { let spend: Double?; let max_budget: Double?; let budget_reset_at: String? }
            let info: Info
        }
        guard let info = (try? JSONDecoder().decode(Reply.self, from: data))?.info,
              let spend = info.spend, spend >= 0, let limit = info.max_budget, limit > 0 else { return nil }
        if let text = info.budget_reset_at, let reset = date(text) {
            return QuotaWindow(label: "credits", shape: .periodicCounter(used: spend, limit: limit, resetAt: reset))
        }
        return QuotaWindow(label: "credits", shape: .allotment(used: spend, limit: limit, expiresAt: nil))
    }

    /// Os valores vêm na unidade que o site escolheu (dólar, yuan ou tokens): serve a proporção, e
    /// não o número. Chave sem limite vem como cem milhões.
    static func oneAPIQuota(subscription: Data, usage: Data) -> QuotaWindow? {
        struct Plan: Decodable { let hard_limit_usd: Double; let access_until: Double? }
        struct Usage: Decodable { let total_usage: Double }
        guard let plan = try? JSONDecoder().decode(Plan.self, from: subscription), plan.hard_limit_usd > 0, plan.hard_limit_usd < 100_000_000,
              let used = try? JSONDecoder().decode(Usage.self, from: usage), used.total_usage >= 0 else { return nil }
        let expiry = plan.access_until.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil }
        return QuotaWindow(label: "credits", shape: .allotment(used: used.total_usage / 100, limit: plan.hard_limit_usd, expiresAt: expiry))
    }

    private static func date(_ text: String) -> Date? {
        let precise = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // Só milissegundos: o Python escreve microssegundos.
        let short = text.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        return precise.date(from: short) ?? ISO8601DateFormatter().date(from: short)
    }

    private func send(_ url: URL, _ headers: [String: String], body: Data? = nil) async throws -> (Data, Int?) {
        var request = URLRequest(url: url, timeoutInterval: 20)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode)
    }
}

enum CompatibleAPIError: Error, LocalizedError {
    case invalidAddress

    var errorDescription: String? {
        L("Endereço inválido. Use a base da API com https://, como https://api.exemplo.com/v1.")
    }
}

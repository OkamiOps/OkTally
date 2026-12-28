import Foundation

/// https://elevenlabs.io/docs/api-reference/user/subscription/get
final class ElevenLabsUsageProvider: UsageProvider {
    let id: String
    let displayName = "ElevenLabs"
    let authMethod: AuthMethod = .apiKey
    let refreshInterval: TimeInterval = 600
    private let apiKeyProvider: () -> String?
    private let session: URLSession
    static let subscriptionURL = URL(string: "https://api.elevenlabs.io/v1/user/subscription")!

    init(instanceId: String = "elevenlabs", apiKeyProvider: @escaping () -> String?, session: URLSession = .shared) {
        id = instanceId
        self.apiKeyProvider = apiKeyProvider
        self.session = session
    }

    func isAuthenticated() async -> Bool { !(apiKeyProvider() ?? "").isEmpty }

    func fetchSnapshot() async throws -> ProviderSnapshot {
        guard let key = apiKeyProvider(), !key.isEmpty else { throw ProviderAPIError.missingCredential(displayName) }
        var request = URLRequest(url: Self.subscriptionURL, timeoutInterval: 30)
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard apiKeyProvider() == key else { throw CancellationError() }
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 401 || status == 403 {
            // Chave restrita: a chave é válida, só falta liberar a leitura do usuário.
            // Dizer "credencial recusada" mandaria o dono trocar uma chave que está boa.
            if Self.errorStatus(data) == "missing_permissions" {
                throw ProviderAPIError.missingPermission(displayName, "User → Read")
            }
            throw ProviderAPIError.rejectedCredential(displayName)
        }
        guard status == 200 else { throw ProviderAPIError.response(displayName, status) }
        return try Self.snapshot(data: data, instanceId: id)
    }

    private static func errorStatus(_ data: Data) -> String? {
        struct Failure: Decodable {
            struct Detail: Decodable { let status: String? }
            let detail: Detail
        }
        return (try? JSONDecoder().decode(Failure.self, from: data))?.detail.status
    }

    static func snapshot(data: Data, instanceId: String, now: Date = Date()) throws -> ProviderSnapshot {
        struct Response: Decodable {
            let tier: String?
            let character_count: Double
            let character_limit: Double
            let next_character_count_reset_unix: Double?
            let character_refresh_period: String?
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              response.character_count >= 0, response.character_limit > 0 else {
            throw ProviderAPIError.malformedResponse("ElevenLabs")
        }
        // Planos anuais podem recarregar a cada 3, 6 ou 12 meses: só o ciclo mensal entra
        // na previsão de ritmo, que supõe uma janela de um mês.
        let isMonthly = response.character_refresh_period == "monthly_period"
        let shape: QuotaShape
        if let reset = response.next_character_count_reset_unix {
            shape = .periodicCounter(used: response.character_count, limit: response.character_limit,
                                     resetAt: Date(timeIntervalSince1970: reset))
        } else {
            shape = .estimated(used: response.character_count, limit: response.character_limit,
                               basis: .reactiveRateLimit, resetAt: nil)
        }
        let plan = response.tier.map { $0.replacingOccurrences(of: "_", with: " ").capitalized }
        return ProviderSnapshot(
            providerId: instanceId, fetchedAt: now,
            quotas: [QuotaWindow(label: isMonthly ? "monthly" : "credits", shape: shape,
                                 renewalCadence: isMonthly ? .monthly : nil)],
            usageDetail: nil, planLabel: plan
        )
    }
}

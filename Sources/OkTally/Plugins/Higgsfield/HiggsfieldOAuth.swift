import Foundation

/// Login no servidor MCP oficial do Higgsfield (`mcp.higgsfield.ai`), o único lugar
/// público que devolve os créditos do PLANO: a API do Higgsfield é outro produto, com
/// saldo próprio em dólar.
///
/// Os endpoints vêm da descoberta padrão do MCP (`/.well-known/oauth-protected-resource`
/// aponta para o Clerk em `higgsfield.ai/_clerk`). Não há client id fixo: como qualquer
/// cliente MCP, o OkTally se registra dinamicamente (RFC 7591) como cliente público a
/// cada login, e o client id fica guardado junto do token — a renovação precisa dele.
enum HiggsfieldOAuth {
    static let providerId = "higgsfield"
    static let clientIdKey = "client_id"
    static let resource = "https://mcp.higgsfield.ai/mcp"
    static let registrationURL = URL(string: "https://higgsfield.ai/_clerk/oauth/register")!
    static let redirectPort = 14573
    static let redirectURI = "http://127.0.0.1:14573/callback"
    static let scopes = ["openid", "email", "offline_access"]

    static func config(instanceId: String, clientId: String) -> OAuthConfig {
        OAuthConfig(
            providerId: instanceId,
            authorizeURL: URL(string: "https://higgsfield.ai/_clerk/oauth/authorize")!,
            tokenURL: URL(string: "https://higgsfield.ai/_clerk/oauth/token")!,
            clientId: clientId,
            scopes: scopes,
            redirectURI: redirectURI,
            redirectPort: redirectPort,
            resource: resource
        )
    }

    static func registerClient(session: URLSession = .shared) async throws -> String {
        struct Registration: Decodable { let client_id: String }
        var request = URLRequest(url: registrationURL, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "client_name": "OkTally",
            "redirect_uris": [redirectURI],
            "grant_types": ["authorization_code", "refresh_token"],
            "response_types": ["code"],
            "token_endpoint_auth_method": "none",
            "scope": scopes.joined(separator: " ")
        ])
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        guard let status, (200..<300).contains(status) else { throw ProviderAPIError.response("Higgsfield", status) }
        guard let id = try? JSONDecoder().decode(Registration.self, from: data).client_id, !id.isEmpty else {
            throw ProviderAPIError.malformedResponse("Higgsfield")
        }
        return id
    }

    /// Registro + navegador + troca do código. Grava o client id no próprio token.
    static func login(instanceId: String, browserFlow: BrowserOAuthFlow, tokenStore: TokenStoring) async throws {
        let clientId = try await registerClient()
        let token = try await browserFlow.login(config: config(instanceId: instanceId, clientId: clientId))
        try tokenStore.save(attaching(clientId: clientId, to: token), providerId: instanceId)
    }

    static func attaching(clientId: String, to token: OAuthToken) -> OAuthToken {
        var extra = token.extra
        extra[clientIdKey] = clientId
        return OAuthToken(accessToken: token.accessToken, refreshToken: token.refreshToken,
                          expiresAt: token.expiresAt, extra: extra)
    }
}

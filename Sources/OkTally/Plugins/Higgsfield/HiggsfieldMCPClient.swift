import Foundation

struct HiggsfieldBalance: Decodable, Equatable {
    let credits: Double
    let subscription_plan_type: String?
}

struct HiggsfieldTransaction: Decodable, Equatable {
    let display_name: String?
    let credits: Double
    let action: String
    let created_at: String
}

struct HiggsfieldTransactionPage: Decodable, Equatable {
    let items: [HiggsfieldTransaction]
    let next_cursor: Int?
}

protocol HiggsfieldFetching {
    func balance(accessToken: String) async throws -> HiggsfieldBalance
    func transactions(accessToken: String, cursor: Int?) async throws -> HiggsfieldTransactionPage
}

/// Cliente MCP mínimo (Streamable HTTP): abre a sessão e chama duas ferramentas somente
/// de leitura, `balance` e `transactions`. Nenhuma das duas gasta créditos.
final class HiggsfieldMCPClient: HiggsfieldFetching {
    static let endpoint = URL(string: HiggsfieldOAuth.resource)!
    private static let protocolVersion = "2025-06-18"
    private let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    func balance(accessToken: String) async throws -> HiggsfieldBalance {
        try await call("balance", arguments: [:], accessToken: accessToken)
    }

    func transactions(accessToken: String, cursor: Int?) async throws -> HiggsfieldTransactionPage {
        var arguments = ["size": 100]
        if let cursor { arguments["cursor"] = cursor }
        return try await call("transactions", arguments: arguments, accessToken: accessToken)
    }

    private func call<T: Decodable>(_ tool: String, arguments: [String: Int], accessToken: String) async throws -> T {
        let hello = try await post([
            "jsonrpc": "2.0", "id": 1, "method": "initialize",
            "params": [
                "protocolVersion": Self.protocolVersion,
                "capabilities": [String: Any](),
                "clientInfo": ["name": "OkTally", "version": "1"]
            ]
        ], accessToken: accessToken)
        _ = try Self.result(in: hello.data, id: 1)
        _ = try await post(["jsonrpc": "2.0", "method": "notifications/initialized"],
                           accessToken: accessToken, sessionId: hello.sessionId)
        let reply = try await post([
            "jsonrpc": "2.0", "id": 2, "method": "tools/call",
            "params": ["name": tool, "arguments": arguments] as [String: Any]
        ], accessToken: accessToken, sessionId: hello.sessionId)
        return try Self.decodeToolResult(reply.data, id: 2)
    }

    private func post(_ body: [String: Any], accessToken: String, sessionId: String? = nil) async throws -> (data: Data, sessionId: String?) {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(Self.protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")
        if let sessionId { request.setValue(sessionId, forHTTPHeaderField: "Mcp-Session-Id") }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        let http = response as? HTTPURLResponse
        if http?.statusCode == 401 || http?.statusCode == 403 { throw ProviderAPIError.rejectedCredential("Higgsfield") }
        guard let status = http?.statusCode, (200..<300).contains(status) else {
            throw ProviderAPIError.response("Higgsfield", http?.statusCode)
        }
        return (data, http?.value(forHTTPHeaderField: "Mcp-Session-Id"))
    }

    /// O servidor pode responder em JSON puro ou em SSE (`data: {…}`), à escolha dele.
    static func result(in data: Data, id: Int) throws -> [String: Any] {
        var messages: [[String: Any]] = []
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            messages = [object]
        } else {
            let text = String(decoding: data, as: UTF8.self)
                .replacingOccurrences(of: "\r\n", with: "\n")
            for event in text.components(separatedBy: "\n\n") {
                let payload = event.components(separatedBy: "\n")
                    .filter { $0.hasPrefix("data:") }
                    .map { $0.dropFirst(5).trimmingCharacters(in: .whitespaces) }
                    .joined(separator: "\n")
                if let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] {
                    messages.append(object)
                }
            }
        }
        guard let message = messages.first(where: { $0["id"] as? Int == id }),
              let result = message["result"] as? [String: Any] else {
            throw ProviderAPIError.malformedResponse("Higgsfield")
        }
        return result
    }

    static func decodeToolResult<T: Decodable>(_ data: Data, id: Int) throws -> T {
        let result = try result(in: data, id: id)
        guard result["isError"] as? Bool != true else { throw ProviderAPIError.malformedResponse("Higgsfield") }
        var candidates: [Data] = []
        if let structured = result["structuredContent"] as? [String: Any],
           let encoded = try? JSONSerialization.data(withJSONObject: structured) {
            candidates.append(encoded)
        }
        for block in result["content"] as? [[String: Any]] ?? [] {
            if let text = block["text"] as? String { candidates.append(Data(text.utf8)) }
        }
        for candidate in candidates {
            if let value = try? JSONDecoder().decode(T.self, from: candidate) { return value }
        }
        throw ProviderAPIError.malformedResponse("Higgsfield")
    }
}

// Sources/OkTally/Plugins/Cursor/CursorCLISessionRenewer.swift
import Foundation

/// Mantém viva a sessão do Cursor CLI, a reserva do OkTally para quando a sessão do IDE
/// (~25h) vence com o Cursor fechado.
///
/// O próprio `cursor-agent` só renova perto do fim e só se estiver rodando nessa hora — na
/// prática a sessão vence. Aqui fazemos exatamente a chamada dele (bundle 2026.12.10,
/// `auth/dist/cursor-session-refresh.js`): `POST /oauth/token` com
/// `grant_type=refresh_token`, `client_id="cli"`.
///
/// - **Legada** (`accessToken == refreshToken`): sem prova. A resposta só traz
///   `access_token`, que vira também o de renovação. Conferido ao vivo em 2026-12-15:
///   sessão nova de 60 dias, CLI seguiu logado, token antigo seguiu válido.
/// - **DPoP** (`session_rt_…`): vai com a prova assinada pela chave do CLI
///   (`CursorDPoPKey`); o servidor gira o `refresh_token`. Se a prova for recusada por
///   relógio (`invalid_dpop_proof`), refaz uma vez na hora do servidor (cabeçalho `Date`),
///   como o CLI. Não exercitado ao vivo: em 2026-12-15 o servidor recusava converter a
///   sessão do CLI desta conta (`session_conversion: keep_current_session`).
///
/// Convivência com o CLI, dono dos dados: renova só passada metade da vida da sessão;
/// grava só se o `refreshToken` guardado não mudou (`replace` faz compare-and-swap); nunca
/// apaga nada — `shouldLogout` ou erro só ficam para a próxima tentativa (1 h depois).
final class CursorCLISessionRenewer {
    enum Outcome: Equatable {
        case noSession, notDue, unsupported, backingOff, renewed, replacedMeanwhile, failed
    }

    struct Response {
        let data: Data
        let status: Int
        let date: String?
    }

    static let tokenURL = URL(string: "https://api2.cursor.sh/oauth/token")!
    private static let defaultLifetime: TimeInterval = 60 * 86400
    private static let retryAfterFailure: TimeInterval = 3600
    /// Depois de ver que não está na hora, não reler o armazenamento por um tempo (o
    /// Keychain custa três chamadas ao `security`; o GrokBot busca a cada 2 min).
    private static let recheckAfterNotDue: TimeInterval = 15 * 60

    private let store: CursorCLISessionStore
    private let now: () -> Date
    private let post: (Data, [String: String]) async throws -> Response
    private let lock = NSLock()
    private var lastFailure: Date?
    private var quietUntil: Date?
    private var inFlight = false

    init(
        store: CursorCLISessionStore,
        now: @escaping () -> Date = Date.init,
        post: ((Data, [String: String]) async throws -> Response)? = nil
    ) {
        self.store = store
        self.now = now
        self.post = post ?? { body, headers in
            var request = URLRequest(url: CursorCLISessionRenewer.tokenURL)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            for (field, value) in headers { request.setValue(value, forHTTPHeaderField: field) }
            request.httpBody = body
            request.timeoutInterval = 20
            let (data, response) = try await URLSession.shared.data(for: request)
            let http = response as? HTTPURLResponse
            return Response(data: data, status: http?.statusCode ?? -1, date: http?.value(forHTTPHeaderField: "Date"))
        }
    }

    @discardableResult
    func renewIfNeeded() async -> Outcome {
        guard begin() else { return .backingOff }
        let outcome = await attempt()
        finish(outcome)
        return outcome
    }

    // MARK: - Etapas

    private func attempt() async -> Outcome {
        guard let session = store.read() else { return .noSession }
        let key: CursorDPoPKey?
        if session.isDPoP {
            guard let key0 = session.dpopKey.flatMap(CursorDPoPKey.init(serialized:)) else { return .unsupported }
            key = key0
        } else {
            key = nil
        }
        guard isDue(session) else { return .notDue }

        guard let body = try? JSONSerialization.data(withJSONObject: [
            "grant_type": "refresh_token",
            "client_id": "cli",
            "refresh_token": session.refreshToken
        ]) else { return .failed }

        var serverOffset: TimeInterval = 0
        guard var response = await send(body, key: key, offset: serverOffset) else { return .failed }
        if let key, response.status == 401, Self.error(in: response) == "invalid_dpop_proof",
           let serverNow = response.date.flatMap(Self.httpDate) {
            serverOffset = serverNow.timeIntervalSince(now())
            guard let retried = await send(body, key: key, offset: serverOffset) else { return .failed }
            response = retried
        }

        guard response.status == 200,
              let json = (try? JSONSerialization.jsonObject(with: response.data)) as? [String: Any],
              json["shouldLogout"] as? Bool != true,
              let access = json["access_token"] as? String, !access.isEmpty
        else { return .failed }
        // Igual ao CLI: sem `refresh_token` na resposta, a DPoP mantém o atual e a legada
        // passa a renovar com o próprio token novo.
        let refresh = (json["refresh_token"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (session.isDPoP ? session.refreshToken : access)

        return store.replace(expectedRefreshToken: session.refreshToken, accessToken: access, refreshToken: refresh)
            ? .renewed : .replacedMeanwhile
    }

    private func send(_ body: Data, key: CursorDPoPKey?, offset: TimeInterval) async -> Response? {
        var headers: [String: String] = [:]
        if let key {
            guard let proof = key.proof(method: "POST", url: Self.tokenURL, at: now().addingTimeInterval(offset)) else {
                return nil
            }
            headers["DPoP"] = proof
        }
        return try? await post(body, headers)
    }

    /// Renova passada metade da vida do token que as APIs usam (`exp − time`; sem `time`,
    /// 60 dias). DPoP sem access token legível precisa de um já.
    private func isDue(_ session: CursorCLISession) -> Bool {
        guard let token = session.usableToken else { return true }
        guard let payload = JWT.decodePayload(token), let exp = Self.seconds(payload["exp"]) else {
            return session.isDPoP
        }
        let lifetime = Self.seconds(payload["time"]).map { exp - $0 }.flatMap { $0 > 0 ? $0 : nil }
            ?? Self.defaultLifetime
        return exp - now().timeIntervalSince1970 < lifetime / 2
    }

    private func begin() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let current = now()
        if inFlight { return false }
        if let lastFailure, current.timeIntervalSince(lastFailure) < Self.retryAfterFailure { return false }
        if let quietUntil, current < quietUntil { return false }
        inFlight = true
        return true
    }

    private func finish(_ outcome: Outcome) {
        lock.lock()
        inFlight = false
        lastFailure = outcome == .failed ? now() : nil
        quietUntil = outcome == .notDue ? now().addingTimeInterval(Self.recheckAfterNotDue) : nil
        lock.unlock()
    }

    // MARK: - Utilidades

    private static func error(in response: Response) -> String? {
        ((try? JSONSerialization.jsonObject(with: response.data)) as? [String: Any])?["error"] as? String
    }

    /// `exp`/`time` do Cursor chegam como número ou como texto (o `time` é texto).
    private static func seconds(_ value: Any?) -> TimeInterval? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return TimeInterval(value) }
        if let value = value as? String { return TimeInterval(value) }
        return nil
    }

    private static func httpDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: value)
    }
}

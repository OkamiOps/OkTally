// Sources/OkTally/Plugins/Cursor/CursorCLISessionRenewer.swift
import Foundation

/// Mantém viva a sessão do Cursor CLI (`~/.cursor/auth.json`), a reserva do OkTally para
/// quando a sessão do IDE (~25h) vence com o Cursor fechado.
///
/// O próprio `cursor-agent` só renova nos últimos 5 minutos da sessão de 60 dias e só se
/// estiver rodando nessa hora — na prática ela vence. Aqui fazemos exatamente a chamada
/// dele (bundle 2026.12.10, `cursor-session-refresh.js`): `POST /oauth/token` com
/// `grant_type=refresh_token`, `client_id="cli"`. Para sessão legada (`accessToken ==
/// refreshToken`, sem DPoP) a resposta traz só `access_token`, e o token novo passa a ser
/// também o de renovação. Conferido ao vivo em 2026-12-15: devolveu sessão nova de 60 dias,
/// o CLI continuou logado e o token antigo seguiu válido (não há revogação) — então
/// renovar em paralelo com o CLI não derruba ninguém.
///
/// Regras de convivência com o CLI, dono do arquivo:
/// - só renova passada metade da vida da sessão (~1 chamada a cada 30 dias);
/// - grava só se o arquivo ainda tiver o mesmo `refreshToken` que foi renovado (se o CLI
///   renovou no meio-tempo, a dele vale), troca atômica, permissão 0600, demais campos intactos;
/// - nunca apaga nada: `shouldLogout` ou erro só ficam para a próxima tentativa;
/// - sessão já convertida para DPoP (`session_rt_…`) exige a chave do dispositivo do CLI: não mexe.
final class CursorCLISessionRenewer {
    enum Outcome: Equatable {
        case noSession, notDue, unsupported, backingOff, renewed, replacedMeanwhile, failed
    }

    static let tokenURL = URL(string: "https://api2.cursor.sh/oauth/token")!
    private static let defaultLifetime: TimeInterval = 60 * 86400
    private static let retryAfterFailure: TimeInterval = 3600

    private let path: String
    private let now: () -> Date
    private let post: (Data) async throws -> (Data, Int)
    private let lock = NSLock()
    private var lastFailure: Date?
    private var inFlight = false

    init(
        path: String = NSHomeDirectory() + "/.cursor/auth.json",
        now: @escaping () -> Date = Date.init,
        post: ((Data) async throws -> (Data, Int))? = nil
    ) {
        self.path = path
        self.now = now
        self.post = post ?? { body in
            var request = URLRequest(url: CursorCLISessionRenewer.tokenURL)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
            request.timeoutInterval = 20
            let (data, response) = try await URLSession.shared.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? -1)
        }
    }

    @discardableResult
    func renewIfNeeded() async -> Outcome {
        guard let stored = readStored(), let refreshToken = stored["refreshToken"] as? String,
              !refreshToken.isEmpty else { return .noSession }
        if refreshToken.hasPrefix("session_rt_") { return .unsupported }
        let accessToken = (stored["accessToken"] as? String) ?? refreshToken
        guard isDue(accessToken) else { return .notDue }
        guard begin() else { return .backingOff }

        let outcome = await renew(refreshToken: refreshToken)
        finish(failed: outcome == .failed)
        return outcome
    }

    // MARK: - Etapas

    private func renew(refreshToken: String) async -> Outcome {
        let body = try? JSONSerialization.data(withJSONObject: [
            "grant_type": "refresh_token",
            "client_id": "cli",
            "refresh_token": refreshToken
        ])
        guard let body, let (data, status) = try? await post(body), status == 200,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              json["shouldLogout"] as? Bool != true,
              let newAccess = json["access_token"] as? String, !newAccess.isEmpty
        else { return .failed }
        let newRefresh = (json["refresh_token"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? newAccess

        // Compare-and-swap: relê na hora de gravar.
        guard var current = readStored() else { return .replacedMeanwhile }
        guard current["refreshToken"] as? String == refreshToken else { return .replacedMeanwhile }
        current["accessToken"] = newAccess
        current["refreshToken"] = newRefresh
        return write(current) ? .renewed : .failed
    }

    /// Renova passada metade da vida (`exp − time`); sem `time`, assume 60 dias.
    /// Token sem `exp` não dá para julgar — fica como está.
    private func isDue(_ token: String) -> Bool {
        guard let payload = JWT.decodePayload(token), let exp = Self.seconds(payload["exp"]) else { return false }
        let lifetime = Self.seconds(payload["time"]).map { exp - $0 }.flatMap { $0 > 0 ? $0 : nil }
            ?? Self.defaultLifetime
        return exp - now().timeIntervalSince1970 < lifetime / 2
    }

    private func begin() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if inFlight { return false }
        if let lastFailure, now().timeIntervalSince(lastFailure) < Self.retryAfterFailure { return false }
        inFlight = true
        return true
    }

    private func finish(failed: Bool) {
        lock.lock()
        inFlight = false
        lastFailure = failed ? now() : nil
        lock.unlock()
    }

    // MARK: - Arquivo

    private func readStored() -> [String: Any]? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Temporário 0600 no mesmo diretório + `rename`: o CLI nunca lê arquivo pela metade.
    private func write(_ json: [String: Any]) -> Bool {
        guard let data = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted]) else { return false }
        let tmp = path + ".oktally-\(UUID().uuidString).tmp"
        guard FileManager.default.createFile(atPath: tmp, contents: data, attributes: [.posixPermissions: 0o600]) else {
            return false
        }
        if rename(tmp, path) != 0 {
            try? FileManager.default.removeItem(atPath: tmp)
            return false
        }
        return true
    }

    private static func seconds(_ value: Any?) -> TimeInterval? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return TimeInterval(value) }
        return nil
    }
}

// Sources/OkTally/Plugins/Cursor/CursorSessionSource.swift
import Foundation

/// Sessão do Cursor CLI (`cursor-agent login`), gravada em `~/.cursor/auth.json`.
///
/// É um "deep login" próprio do CLI: JWT `type=session` de 60 dias, sem a chave de
/// dispositivo DPoP que prende a sessão do IDE ao processo dele. Conferido ao vivo em
/// 2026-12-15: mesma conta (`sub`) do IDE, `GetCurrentPeriodUsage` e `GetSandUsageStatus`
/// respondem 200 com ela enquanto a sessão do IDE (≈25h) estava vencida.
/// Só leitura: o OkTally nunca renova nem regrava esse arquivo.
final class CursorCLISessionReader: CursorTokenReading {
    private let path: String

    init(path: String = NSHomeDirectory() + "/.cursor/auth.json") {
        self.path = path
    }

    func readAccessToken() -> String? {
        guard let data = FileManager.default.contents(atPath: path),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let token = json["accessToken"] as? String, !token.isEmpty else { return nil }
        return token
    }
}

/// Sessão da conta legada do Cursor (a do IDE), com o CLI como reserva.
///
/// Desde o Cursor 3.34 (2026-12) a sessão do IDE dura ~25h e só o IDE ABERTO a renova:
/// com o Cursor fechado por mais de um dia, Cursor e GrokBot paravam juntos no OkTally.
/// Aqui a sessão do IDE continua preferida enquanto vale (é ela que reflete trocas de
/// conta no IDE); vencida, entra a do CLI — mas só se for a MESMA conta, para nunca
/// mostrar os números de outra pessoa. Sem nenhuma válida, devolve a do IDE mesmo
/// vencida: o 401 vira "sessão expirou", que é a explicação certa.
final class CursorSessionSource: CursorTokenReading {
    /// Sessão a menos disso do fim conta como vencida: a busca não deve cair no meio.
    private static let expiryMargin: TimeInterval = 120

    private let ide: CursorTokenReading
    private let cli: CursorTokenReading
    private let renewer: CursorCLISessionRenewer?
    private let now: () -> Date

    init(
        ide: CursorTokenReading = CursorTokenReader(),
        cli: CursorTokenReading = CursorCLISessionReader(),
        renewer: CursorCLISessionRenewer? = CursorCLISessionRenewer(),
        now: @escaping () -> Date = Date.init
    ) {
        self.ide = ide
        self.cli = cli
        self.renewer = renewer
        self.now = now
    }

    /// Mantém a reserva viva mesmo com o IDE em dia: é justamente quando o IDE fica
    /// fechado que ela precisa estar válida. Barato — só vai à rede a cada ~30 dias.
    func prepare() async {
        await renewer?.renewIfNeeded()
    }

    func readAccessToken() -> String? {
        let ideToken = ide.readAccessToken()
        if let ideToken, isUsable(ideToken) { return ideToken }

        if let cliToken = cli.readAccessToken(), isUsable(cliToken),
           ideToken.map({ sameAccount($0, cliToken) }) ?? true {
            return cliToken
        }
        return ideToken
    }

    func hasCredential() -> Bool {
        ide.hasCredential() || cli.readAccessToken() != nil
    }

    /// Só importa quando não há token nenhum; aí o motivo é o do IDE (ex.: Keychain negado).
    func unavailableError() -> Error? { ide.unavailableError() }

    func readMembershipType() -> String? { ide.readMembershipType() }

    /// Token opaco (sem `exp`) não dá para julgar: usa como está.
    private func isUsable(_ token: String) -> Bool {
        guard let expiry = Self.expiry(of: token) else { return true }
        return expiry > now().addingTimeInterval(Self.expiryMargin)
    }

    private func sameAccount(_ a: String, _ b: String) -> Bool {
        guard let subA = JWT.decodePayload(a)?["sub"] as? String,
              let subB = JWT.decodePayload(b)?["sub"] as? String else { return false }
        return subA == subB
    }

    private static func expiry(of token: String) -> Date? {
        guard let payload = JWT.decodePayload(token) else { return nil }
        if let exp = payload["exp"] as? Double { return Date(timeIntervalSince1970: exp) }
        if let exp = payload["exp"] as? Int { return Date(timeIntervalSince1970: TimeInterval(exp)) }
        return nil
    }
}

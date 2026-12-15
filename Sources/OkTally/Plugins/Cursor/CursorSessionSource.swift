// Sources/OkTally/Plugins/Cursor/CursorSessionSource.swift
import Foundation

/// Reservas do Cursor CLI, uma por armazenamento, com um renovador cada. Compartilhadas
/// pelo app inteiro (Cursor, GrokBot e Análise) para nunca renovar a mesma sessão em
/// paralelo — numa sessão DPoP o `refresh_token` gira a cada renovação.
final class CursorCLISessions {
    static let shared = CursorCLISessions(stores: [CursorCLIKeychainStore(), CursorCLIFileStore()])

    let stores: [CursorCLISessionStore]
    let renewers: [CursorCLISessionRenewer]

    init(stores: [CursorCLISessionStore], renewers: [CursorCLISessionRenewer]? = nil) {
        self.stores = stores
        self.renewers = renewers ?? stores.map { CursorCLISessionRenewer(store: $0) }
    }

    func renewIfNeeded() async {
        for renewer in renewers { await renewer.renewIfNeeded() }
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
    private let cli: [CursorTokenReading]
    private let renew: () async -> Void
    private let now: () -> Date

    convenience init(sessions: CursorCLISessions = .shared, now: @escaping () -> Date = Date.init) {
        self.init(ide: CursorTokenReader(), cli: sessions.stores, renew: { await sessions.renewIfNeeded() }, now: now)
    }

    init(
        ide: CursorTokenReading,
        cli: [CursorTokenReading],
        renew: @escaping () async -> Void = {},
        now: @escaping () -> Date = Date.init
    ) {
        self.ide = ide
        self.cli = cli
        self.renew = renew
        self.now = now
    }

    /// Mantém as reservas vivas mesmo com o IDE em dia: é justamente quando o IDE fica
    /// fechado que elas precisam estar válidas. Barato — a legada só vai à rede a cada ~30 dias.
    func prepare() async {
        await renew()
    }

    func readAccessToken() -> String? {
        let ideToken = ide.readAccessToken()
        if let ideToken, isUsable(ideToken) { return ideToken }

        // Reservas lidas só quando precisa (o Keychain custa uma chamada ao `security`).
        for reader in cli {
            if let cliToken = reader.readAccessToken(), isUsable(cliToken),
               ideToken.map({ sameAccount($0, cliToken) }) ?? true {
                return cliToken
            }
        }
        return ideToken
    }

    func hasCredential() -> Bool {
        ide.hasCredential() || cli.contains { $0.readAccessToken() != nil }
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

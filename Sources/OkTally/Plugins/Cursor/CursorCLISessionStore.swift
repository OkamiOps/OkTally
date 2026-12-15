// Sources/OkTally/Plugins/Cursor/CursorCLISessionStore.swift
import Foundation

/// Sessão do Cursor CLI como o próprio CLI a guarda (bundle 2026.12.10, `cli-credentials`).
/// Legada: `accessToken == refreshToken` (JWT `type=session`, 60 dias). Convertida para
/// DPoP: `refreshToken` começa com `session_rt_`, `accessToken` curto, `dpopKey` presente.
struct CursorCLISession: Equatable {
    var accessToken: String?
    var refreshToken: String
    var dpopKey: String?

    var isDPoP: Bool { refreshToken.hasPrefix("session_rt_") }

    /// Token para as APIs: na legada, o de renovação também serve.
    var usableToken: String? {
        if let accessToken, !accessToken.isEmpty { return accessToken }
        return isDPoP ? nil : refreshToken
    }
}

/// Onde o CLI guarda a sessão. Só o necessário para ler e trocar tokens sem atropelar o CLI.
protocol CursorCLISessionStore: AnyObject, CursorTokenReading {
    func read() -> CursorCLISession?
    /// Troca os tokens só se o `refreshToken` guardado ainda for `expectedRefreshToken`
    /// (o CLI pode ter renovado no meio-tempo: a dele vale). Nunca mexe na chave DPoP.
    func replace(expectedRefreshToken: String, accessToken: String, refreshToken: String) -> Bool
}

extension CursorCLISessionStore {
    func readAccessToken() -> String? { read()?.usableToken }
}

// MARK: - Arquivo (`~/.cursor/auth.json`)

/// Armazenamento `file` do CLI. No macOS o `cursor-agent` padrão usa o Keychain; este
/// arquivo é escrito por quem roda o CLI com `store: "file"` — no Mac do dono existe e é
/// da mesma conta, então vale como mais uma reserva.
final class CursorCLIFileStore: CursorCLISessionStore {
    private let path: String

    init(path: String = NSHomeDirectory() + "/.cursor/auth.json") {
        self.path = path
    }

    func read() -> CursorCLISession? {
        guard let json = readJSON(), let refresh = json["refreshToken"] as? String, !refresh.isEmpty else {
            return nil
        }
        return CursorCLISession(
            accessToken: (json["accessToken"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            refreshToken: refresh,
            dpopKey: (json["dpopKey"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    func replace(expectedRefreshToken: String, accessToken: String, refreshToken: String) -> Bool {
        guard var json = readJSON(), json["refreshToken"] as? String == expectedRefreshToken else { return false }
        json["accessToken"] = accessToken
        json["refreshToken"] = refreshToken
        return write(json)
    }

    private func readJSON() -> [String: Any]? {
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
}

// MARK: - Keychain (padrão do `cursor-agent` no macOS)

/// Executa `/usr/bin/security`. Injetável para teste.
protocol SecurityCommandRunning {
    func run(_ arguments: [String], stdin: String?) -> (status: Int32, stdout: String)
}

struct SecurityCommandRunner: SecurityCommandRunning {
    func run(_ arguments: [String], stdin: String?) -> (status: Int32, stdout: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let input = Pipe()
        process.standardInput = stdin == nil ? FileHandle.nullDevice : input
        do { try process.run() } catch { return (-1, "") }
        if let stdin {
            input.fileHandleForWriting.write(Data(stdin.utf8))
            try? input.fileHandleForWriting.close()
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}

/// Itens `cursor-access-token`, `cursor-refresh-token` e `cursor-dpop-key` (conta
/// `cursor-user`) que o `cursor-agent` grava pelo `/usr/bin/security`. Como foi o próprio
/// `security` que criou os itens, a ACL confia nele: ler e regravar por ele não abre
/// pedido de permissão (conferido ao vivo em 2026-12-15). A gravação vai por stdin
/// (`security -i`), como o CLI faz, para o token não aparecer na lista de processos.
final class CursorCLIKeychainStore: CursorCLISessionStore {
    private static let account = "cursor-user"
    private static let accessService = "cursor-access-token"
    private static let refreshService = "cursor-refresh-token"
    private static let dpopKeyService = "cursor-dpop-key"

    private let runner: SecurityCommandRunning

    init(runner: SecurityCommandRunning = SecurityCommandRunner()) {
        self.runner = runner
    }

    func read() -> CursorCLISession? {
        guard let refresh = item(Self.refreshService) else { return nil }
        return CursorCLISession(accessToken: item(Self.accessService), refreshToken: refresh, dpopKey: item(Self.dpopKeyService))
    }

    /// Só o access token: é o que a busca precisa, sem ler os outros dois itens.
    func readAccessToken() -> String? {
        if let access = item(Self.accessService) { return access }
        guard let refresh = item(Self.refreshService), !refresh.hasPrefix("session_rt_") else { return nil }
        return refresh
    }

    /// Mesma ordem do CLI (`writeKeyThenTokens`): renovação primeiro, depois acesso.
    /// Confere relendo — o modo `-i` do `security` não devolve erro no código de saída.
    func replace(expectedRefreshToken: String, accessToken: String, refreshToken: String) -> Bool {
        guard Self.isSafe(accessToken), Self.isSafe(refreshToken),
              item(Self.refreshService) == expectedRefreshToken else { return false }
        let commands = [
            "add-generic-password -a \(Self.account) -s \(Self.refreshService) -w \(refreshToken) -U",
            "add-generic-password -a \(Self.account) -s \(Self.accessService) -w \(accessToken) -U"
        ].joined(separator: "\n") + "\n"
        _ = runner.run(["-i"], stdin: commands)
        return item(Self.refreshService) == refreshToken && item(Self.accessService) == accessToken
    }

    private func item(_ service: String) -> String? {
        let result = runner.run(["find-generic-password", "-a", Self.account, "-s", service, "-w"], stdin: nil)
        guard result.status == 0 else { return nil }
        let value = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// Tokens do Cursor são JWT/base64url: nada que o `security -i` possa interpretar.
    private static func isSafe(_ token: String) -> Bool {
        !token.isEmpty && token.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }
    }
}

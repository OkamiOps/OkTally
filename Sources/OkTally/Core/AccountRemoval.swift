// Sources/OkTally/Core/AccountRemoval.swift
import Foundation

enum AccountError: LocalizedError, Equatable {
    /// Conta que lê um app de terceiros (Cursor, Antigravity, Copilot, MiMo) ou o
    /// GrokBot, que segue o Cursor dele.
    case cannotRemove(String)
    case unknownAccount(String)

    var errorDescription: String? {
        switch self {
        case .cannotRemove:
            return L("Esta conta vem de um app instalado neste Mac e não pode ser removida.")
        case .unknownAccount:
            return L("Conta não encontrada.")
        }
    }
}

enum AccountRemoval {
    /// Contas legadas que leem um IDE/app instalado não podem sair (voltariam no próximo
    /// launch de qualquer jeito); o GrokBot sai junto do Cursor dele, nunca sozinho. E a
    /// legada de um tipo que não aceita conta nova (OpenCode) também fica: removida, não
    /// haveria como adicioná-la de volta.
    static func canRemove(_ id: String) -> Bool {
        guard let kind = AccountID.kind(of: id) else { return false }
        if kind == .grokbot { return false }
        guard AccountID.isLegacy(id) else { return true }
        return !kind.legacyIsMachineBound && AccountKind.addableKinds.contains(kind)
    }

    /// Ids que saem junto: a conta do Cursor leva o GrokBot gêmeo.
    static func cascadeIds(for id: String) -> [String] {
        AccountID.kind(of: id) == .cursor ? [id, AccountID.grokBotId(forCursor: id)] : [id]
    }
}

import Foundation

enum AccountError: LocalizedError, Equatable {
    /// O GrokBot segue o Cursor dele.
    case cannotRemove(String)
    case unknownAccount(String)

    var errorDescription: String? {
        switch self {
        case .cannotRemove:
            return L("Esta conta segue a do Cursor e sai junto com ela.")
        case .unknownAccount:
            return L("Conta não encontrada.")
        }
    }
}

enum AccountRemoval {
    /// Toda conta pode sair, também as que leem um programa deste Mac. O GrokBot sai junto do Cursor
    /// dele, nunca sozinho.
    static func canRemove(_ id: String) -> Bool { AccountID.kind(of: id).map { $0 != .grokbot } ?? false }

    /// Ids que saem junto: a conta do Cursor leva o GrokBot gêmeo.
    static func cascadeIds(for id: String) -> [String] {
        AccountID.kind(of: id) == .cursor ? [id, AccountID.grokBotId(forCursor: id)] : [id]
    }
}

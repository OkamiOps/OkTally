import Foundation

/// Credencial de duas partes (AccessKey ID e segredo, ou endereço e chave) guardada como um segredo
/// só: assim ela anda pelo mesmo caminho das outras chaves até o Keychain. A quebra de linha separa
/// porque nenhuma das partes pode ter uma.
struct TwoPartKey: Equatable {
    var first: String
    var second: String

    init(first: String, second: String) {
        self.first = first
        self.second = second
    }

    init(stored: String) {
        let parts = stored.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        first = parts.first ?? ""
        second = parts.count > 1 ? parts[1] : ""
    }

    var stored: String { first + "\n" + second }

    /// Sem espaços em volta. `nil` = falta uma das partes.
    var complete: TwoPartKey? {
        let a = first.trimmingCharacters(in: .whitespacesAndNewlines), b = second.trimmingCharacters(in: .whitespacesAndNewlines)
        return a.isEmpty || b.isEmpty ? nil : TwoPartKey(first: a, second: b)
    }
}

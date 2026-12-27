// Sources/OkTally/Core/Updates/WhatsNew.swift

/// O que esta versão traz, mostrado uma vez no menu depois que o app se atualizou sozinho.
///
/// Uma linha por novidade que dá para perceber usando o app; o resto fica no CHANGELOG.
/// Troca junto com `CFBundleShortVersionString` (há teste para isso).
enum WhatsNew {
    static let version = "0.14.0"

    static var lines: [String] {
        [
            L("O OkTally agora se atualiza sozinho: baixa em segundo plano e reinicia quando você não está usando."),
            L("Para desligar, ou verificar na hora: Preferências, aba Sistema.")
        ]
    }
}

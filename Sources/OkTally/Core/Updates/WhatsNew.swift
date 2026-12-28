// Sources/OkTally/Core/Updates/WhatsNew.swift

/// O que esta versão traz, mostrado uma vez no menu depois que o app se atualizou sozinho.
///
/// Uma linha curta por novidade que dá para perceber usando o app; o resto fica no CHANGELOG.
/// Troca junto com `CFBundleShortVersionString` (há teste para isso).
enum WhatsNew {
    static let version = "0.15.0"

    static var lines: [String] {
        [
            L("Higgsfield: créditos do mês e quando renovam. Entre em Contas → Adicionar conta."),
            L("ElevenLabs: créditos do plano e quando renovam, com uma chave de API.")
        ]
    }
}

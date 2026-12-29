// Sources/OkTally/Core/Updates/WhatsNew.swift

/// O que esta versão traz, mostrado uma vez no menu depois que o app se atualizou sozinho.
///
/// Uma linha curta por novidade que dá para perceber usando o app; o resto fica no CHANGELOG.
/// Troca junto com `CFBundleShortVersionString` (há teste para isso).
enum WhatsNew {
    static let version = "0.16.2"

    static var lines: [String] {
        [
            L("Versão nova: o OkTally é avisado na hora em que ela sai, sem ficar procurando."),
            L("Alibaba Cloud: os cupons voltam a ser lidos, com o saldo e o vencimento."),
            L("Alibaba Cloud: quanto resta dos cupons de crédito. Entre em Contas → Adicionar conta."),
            L("API compatível: ligue um serviço no padrão da OpenAI ou da Anthropic."),
            L("100% agora é só quando nada foi gasto. No Kiro, um uso pequeno sumia no arredondamento.")
        ]
    }
}

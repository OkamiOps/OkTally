// Sources/OkTally/Core/Updates/WhatsNew.swift

/// O que esta versão traz, mostrado uma vez no menu depois que o app se atualizou sozinho.
///
/// Uma linha curta por novidade que dá para perceber usando o app; o resto fica no CHANGELOG.
/// Troca junto com `CFBundleShortVersionString` (há teste para isso).
enum WhatsNew {
    static let version = "0.16.1"

    static var lines: [String] {
        [
            L("O OkTally procura versão nova ao abrir e a cada 10 minutos, sem você clicar."),
            L("Alibaba Cloud: o erro agora diz o motivo, como a chave presa a outra rede."),
            L("Alibaba Cloud: quanto resta dos cupons de crédito. Entre em Contas → Adicionar conta."),
            L("API compatível: ligue um serviço no padrão da OpenAI ou da Anthropic."),
            L("100% agora é só quando nada foi gasto. No Kiro, um uso pequeno sumia no arredondamento.")
        ]
    }
}

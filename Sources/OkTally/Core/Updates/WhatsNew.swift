// Sources/OkTally/Core/Updates/WhatsNew.swift

/// O que esta versão traz, mostrado uma vez no menu depois que o app se atualizou sozinho.
///
/// Uma linha curta por novidade que dá para perceber usando o app; o resto fica no CHANGELOG.
/// Troca junto com `CFBundleShortVersionString` (há teste para isso).
enum WhatsNew {
    static let version = "0.14.0"

    static var lines: [String] {
        [
            L("Visual novo: uma cor por conta, e de longe você vê o que sobra e o que falta."),
            L("Arraste as contas para a sua ordem: a ilha, a barra e o menu acompanham."),
            L("Avisa antes de uma cota acabar, e diz quem ainda tem sobra."),
            L("Consumo por dia e um calendário do ano, guardados para sempre."),
            L("Atualiza sozinho, quando você não está usando."),
            L("Em Ajustes: tema, tamanho do texto, idioma e cotas para os seus agentes.")
        ]
    }
}

// Sources/OkTally/Core/Localization.swift
import Foundation

/// Localização com o português como língua-base: as CHAVES são as próprias strings em
/// PT (o texto original do app), e `en.lproj/Localizable.strings` fornece a tradução.
/// Chave ausente cai no PT — nunca aparece uma chave crua na tela.
///
/// Todo texto visível passa por `L`/`LF`, e nunca por `Text("literal")`: o SwiftUI só olha
/// o `Bundle.main`, onde os recursos de um pacote SPM não vivem, e só segue o idioma do
/// sistema, que quem usa o app pode ter trocado aqui (`AppLanguage`).
func L(_ key: String) -> String {
    AppLanguage.current.text(key)
}

/// Variante com interpolação: `LF("Reseta em %@", tempo)`.
func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), arguments: args)
}

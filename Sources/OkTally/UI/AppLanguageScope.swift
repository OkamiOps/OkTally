// Sources/OkTally/UI/AppLanguageScope.swift
import SwiftUI

extension View {
    /// Refaz esta parte da tela quando o idioma muda. `L` é uma função comum, que o SwiftUI
    /// não observa: sem trocar a identidade, só as views que por acaso recompusessem
    /// mudariam de idioma, e a tela ficaria misturada.
    ///
    /// O que está aqui DENTRO perde o `@State`. Aplicar no `body` da raiz, e não por fora
    /// dela: assim a página aberta sobrevive à troca.
    func inAppLanguage(_ appModel: AppModel) -> some View {
        environment(\.locale, .app).id(appModel.language)
    }
}

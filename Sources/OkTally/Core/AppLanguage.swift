// Sources/OkTally/Core/AppLanguage.swift
import Foundation
import os

/// Os idiomas que o app fala. O português é o original: as chaves são os próprios textos
/// (ver `L`). O inglês mora em `en.lproj`.
enum AppLanguage: String, CaseIterable, Identifiable {
    case portuguese = "pt"
    case english = "en"

    var id: String { rawValue }

    /// O nome no próprio idioma: quem abriu o app num idioma que não lê precisa achar o seu.
    var ownName: String {
        switch self {
        case .portuguese: return "Português"
        case .english: return "English"
        }
    }

    /// O idioma de quem não escolheu: o primeiro da lista do sistema que o app fala, ou
    /// inglês. Sem isto um Mac em alemão cairia no português, que é a língua das chaves.
    static func automatic(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        preferred.lazy
            .compactMap { Locale(identifier: $0).language.languageCode.flatMap { AppLanguage(rawValue: $0.identifier) } }
            .first ?? .english
    }

    // MARK: - O idioma na tela

    /// Lido de qualquer thread (os provedores montam mensagens fora da principal). Quem
    /// escreve é o `AppModel`, junto com a preferência.
    static var current: AppLanguage {
        get { holder.withLock { $0 } }
        set { holder.withLock { $0 = newValue } }
    }

    private static let holder = OSAllocatedUnfairLock(initialState: AppLanguage.automatic())

    static let englishTable: Bundle = AppResources.bundle.path(forResource: "en", ofType: "lproj")
        .flatMap(Bundle.init(path:)) ?? AppResources.bundle

    func text(_ key: String) -> String {
        switch self {
        case .portuguese: return key
        case .english: return Self.englishTable.localizedString(forKey: key, value: key, table: nil)
        }
    }

    // MARK: - Datas e números

    /// O idioma do app com a região e o relógio do Mac.
    func locale(on mac: Locale = .current) -> Locale {
        guard mac.language.languageCode?.identifier != rawValue else { return mac }
        var components = Locale.Components(languageCode: .init(rawValue), languageRegion: mac.region)
        components.hourCycle = mac.hourCycle
        components.firstDayOfWeek = mac.firstDayOfWeek
        return Locale(components: components)
    }
}

extension Locale {
    /// O formato de tudo o que aparece na tela. `Locale.current` é o do sistema, que pode
    /// estar noutro idioma.
    static var app: Locale { AppLanguage.current.locale() }
}

extension Calendar {
    /// Para os formatadores que tiram o idioma do calendário, e não de um `locale`.
    static var app: Calendar {
        var calendar = Calendar.current
        calendar.locale = .app
        return calendar
    }
}

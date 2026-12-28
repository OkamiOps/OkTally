import XCTest
@testable import OkTally

final class AppLanguageTests: XCTestCase {
    override func tearDown() {
        AppLanguage.current = .automatic()
        super.tearDown()
    }

    // MARK: - Quem não escolheu

    func test_automatic_followsTheFirstSystemLanguageTheAppSpeaks() {
        XCTAssertEqual(AppLanguage.automatic(preferred: ["pt-BR", "en-US"]), .portuguese)
        XCTAssertEqual(AppLanguage.automatic(preferred: ["pt-PT"]), .portuguese)
        XCTAssertEqual(AppLanguage.automatic(preferred: ["en-US", "pt-BR"]), .english)
        XCTAssertEqual(AppLanguage.automatic(preferred: ["de-DE", "pt-BR"]), .portuguese)
    }

    func test_automatic_isEnglishWhenTheSystemSpeaksNeither() {
        XCTAssertEqual(AppLanguage.automatic(preferred: ["de-DE", "fr-FR"]), .english)
        XCTAssertEqual(AppLanguage.automatic(preferred: []), .english)
    }

    // MARK: - Textos

    func test_text_comesInTheCurrentLanguage() {
        AppLanguage.current = .portuguese
        XCTAssertEqual(L("Preferências"), "Preferências")
        XCTAssertEqual(LF("Reseta em %@", "3h"), "Reseta em 3h")

        AppLanguage.current = .english
        XCTAssertEqual(L("Preferências"), "Preferences")
        XCTAssertEqual(LF("Reseta em %@", "3h"), "Resets in 3h")
    }

    /// Texto novo sem tradução aparece em português no meio da tela em inglês, e ninguém
    /// percebe até alguém abrir aquela tela. Aqui falha antes.
    func test_everyTextOnScreenHasAnEnglishVersion() throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Sources/OkTally")
        let call = #/\bLF?\(\s*"((?:[^"\\]|\\.)*)"/#
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        XCTAssertGreaterThan(files.count, 100)

        let missing = "\u{0}sem tradução"
        var untranslated: [String] = []
        for file in files {
            for match in try String(contentsOf: file, encoding: .utf8).matches(of: call) {
                let key = String(match.1).replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
                // Só formatação ("%@: %@") não tem o que traduzir.
                guard key.replacing(#/%[@\d.]*[a-z]?/#, with: "").contains(where: \.isLetter) else { continue }
                if AppLanguage.englishTable.localizedString(forKey: key, value: missing, table: nil) == missing {
                    untranslated.append("\(file.lastPathComponent): \(key)")
                }
            }
        }
        // As janelas de cota chegam por uma tabela, e não por um texto escrito no `L`.
        for text in WindowLabelCatalog.table.values
        where AppLanguage.englishTable.localizedString(forKey: text, value: missing, table: nil) == missing {
            untranslated.append("WindowLabelCatalog: \(text)")
        }
        XCTAssertEqual(untranslated, [])
    }

    // MARK: - Datas e números

    func test_locale_isTheAppLanguageWithTheRegionOfTheMac() {
        // Sistema num idioma e região de outro país, que o macOS guarda no `rg`.
        let mac = Locale(identifier: "en_US@rg=dezzzz")

        let portuguese = AppLanguage.portuguese.locale(on: mac)
        XCTAssertEqual(portuguese.language.languageCode?.identifier, "pt")
        XCTAssertEqual(portuguese.region?.identifier, "DE")
        XCTAssertEqual(ChartHover.dayLabel(Date(timeIntervalSince1970: 1_798_459_200), locale: portuguese), "Seg., 28 de dez.")

        XCTAssertEqual(AppLanguage.english.locale(on: mac), mac)
    }

    func test_locale_keepsTheClockOfTheMac() {
        let noon = Date(timeIntervalSince1970: 1_798_466_400)
        let utc = TimeZone(identifier: "UTC")!
        let brazil = AppLanguage.english.locale(on: Locale(identifier: "pt_BR"))
        XCTAssertEqual(ChartHover.timeLabel(noon, locale: brazil, timeZone: utc), "14:00")
    }

    // MARK: - A escolha

    func test_choice_survivesRelaunch() {
        let defaults = UserDefaults.forTest()
        let store = PreferencesStore(store: defaults)
        XCTAssertNil(store.language)

        store.language = .portuguese
        XCTAssertEqual(PreferencesStore(store: defaults).language, .portuguese)

        store.language = nil
        XCTAssertNil(PreferencesStore(store: defaults).language)
    }

    @MainActor
    func test_choosingALanguage_changesTheTextsRightAway() {
        let model = AppModel.forTest()
        model.language = .portuguese
        XCTAssertEqual(L("Preferências"), "Preferências")

        model.language = .english
        XCTAssertEqual(L("Preferências"), "Preferences")

        model.language = nil
        XCTAssertEqual(AppLanguage.current, .automatic())
    }

    @MainActor
    func test_savedChoice_isInPlaceWhenTheModelIsBorn() {
        let defaults = UserDefaults.forTest()
        PreferencesStore(store: defaults).language = .portuguese

        let model = AppModel.forTest(defaults: defaults)

        XCTAssertEqual(model.language, .portuguese)
        XCTAssertEqual(AppLanguage.current, .portuguese)
    }

    /// O erro que já estava na tela foi escrito no idioma antigo.
    @MainActor
    func test_errorsAlreadyOnScreen_changeLanguageToo() async {
        let provider = FakeUsageProvider(id: "codex", displayName: "Codex")
        provider.isAuthenticatedResult = false
        let model = AppModel.forTest(providers: [provider])
        model.language = .portuguese
        await model.refreshNow()
        for _ in 0..<200 where model.errorsByProvider.isEmpty { await Task.yield() }
        XCTAssertEqual(model.errorsByProvider["codex"], "Não configurado — adicione suas credenciais nas Preferências.")

        model.language = .english

        XCTAssertEqual(model.errorsByProvider["codex"], "Not configured — add your credentials in Preferences.")
    }
}

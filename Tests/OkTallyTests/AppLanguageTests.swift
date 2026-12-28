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
        XCTAssertEqual(L("Ajustes"), "Ajustes")
        XCTAssertEqual(LF("renova em %@", "3 h"), "renova em 3 h")

        AppLanguage.current = .english
        XCTAssertEqual(L("Ajustes"), "Settings")
        XCTAssertEqual(LF("renova em %@", "3 h"), "renews in 3 h")
    }

    private func sources() throws -> [(name: String, code: String)] {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Sources/OkTally")
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        XCTAssertGreaterThan(files.count, 100)
        return try files.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }

    /// O texto saiu da tela: a tradução dele sai também.
    func test_noTranslationOutlivesItsText() throws {
        let code = try sources().map(\.code).joined(), table = try XCTUnwrap(AppLanguage.englishTable.url(forResource: "Localizable", withExtension: "strings"))
        let keys = try XCTUnwrap(NSDictionary(contentsOf: table) as? [String: String]).keys
        XCTAssertGreaterThan(keys.count, 300)
        XCTAssertEqual(keys.filter { !code.contains("\"" + $0.replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n") + "\"") }.sorted(), [])
    }

    /// Texto novo sem tradução aparece em português no meio da tela em inglês, e ninguém
    /// percebe até alguém abrir aquela tela. Aqui falha antes.
    func test_everyTextOnScreenHasAnEnglishVersion() throws {
        let call = #/\b(?:LF?|text)\(\s*"((?:[^"\\]|\\.)*)"/#
        let missing = "\u{0}sem tradução"
        var untranslated: [String] = []
        for file in try sources() {
            for match in file.code.matches(of: call) {
                let key = String(match.1).replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
                // Só formatação ("%@: %@") não tem o que traduzir.
                guard key.replacing(#/%[@\d.]*[a-z]?/#, with: "").contains(where: \.isLetter) else { continue }
                if AppLanguage.englishTable.localizedString(forKey: key, value: missing, table: nil) == missing {
                    untranslated.append("\(file.name): \(key)")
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

        XCTAssertEqual(AppLanguage.english.locale(on: mac), mac)
    }

    func test_locale_keepsTheClockOfTheMac() {
        XCTAssertEqual(AppLanguage.english.locale(on: Locale(identifier: "pt_BR")).hourCycle, .zeroToTwentyThree)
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
        XCTAssertEqual(L("Ajustes"), "Ajustes")

        model.language = .english
        XCTAssertEqual(L("Ajustes"), "Settings")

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
        XCTAssertEqual(model.errorsByProvider["codex"], "Sem login. Entre em Contas.")

        model.language = .english

        XCTAssertEqual(model.errorsByProvider["codex"], "Signed out. Sign in from Accounts.")
    }
}

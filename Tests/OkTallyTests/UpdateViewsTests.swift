// Tests/OkTallyTests/UpdateViewsTests.swift
import XCTest
@testable import OkTally

final class UpdateViewsTests: XCTestCase {
    private let v15 = UpdateRelease(version: "0.15.0", page: nil)

    // MARK: - O aviso no topo do menu

    func test_menuStaysClean_whenThereIsNothingToDecide() {
        XCTAssertNil(UpdateBadge(.idle))
        XCTAssertNil(UpdateBadge(.checking))
        XCTAssertNil(UpdateBadge(.failed(.network)), "sem internet não é assunto do menu")
        XCTAssertNil(UpdateBadge(.failed(.server)), "nem o servidor fora do ar")
        XCTAssertNil(UpdateBadge(.failed(.other("relaunch failed"))))
    }

    func test_menuOffersTheClick_onlyWhenItDoesSomething() throws {
        XCTAssertTrue(try XCTUnwrap(UpdateBadge(.available(v15))).isButton)
        XCTAssertTrue(try XCTUnwrap(UpdateBadge(.ready(v15))).isButton)
        XCTAssertFalse(try XCTUnwrap(UpdateBadge(.downloading(v15, progress: 0.4))).isButton)
        XCTAssertFalse(try XCTUnwrap(UpdateBadge(.installing(v15))).isButton)
    }

    func test_problemsThatStopEveryUpdate_reachTheMenu() {
        XCTAssertNotNil(UpdateBadge(.failed(.notWritable)))
        XCTAssertNotNil(UpdateBadge(.failed(.invalidSignature)))
    }

    func test_badgeNamesTheVersionAndTheProgress() throws {
        XCTAssertTrue(try XCTUnwrap(UpdateBadge(.ready(v15))).text.contains("0.15.0"))
        XCTAssertTrue(try XCTUnwrap(UpdateBadge(.downloading(v15, progress: 0.404))).text.contains("40%"))
        XCTAssertFalse(try XCTUnwrap(UpdateBadge(.downloading(v15, progress: nil))).text.contains("%"))
    }

    // MARK: - O motivo da falha

    /// Com a internet boa, "confira a conexão" manda procurar o defeito no lugar errado.
    func test_onlyNoConnectionAsksToCheckTheConnection() {
        defer { AppLanguage.current = .automatic() }
        for (language, word) in [(AppLanguage.portuguese, "conexão"), (.english, "connection")] {
            AppLanguage.current = language
            XCTAssertTrue(UpdateFailure.network.message.contains(word))
            for failure in [UpdateFailure.server, .invalidSignature, .notWritable] {
                XCTAssertFalse(failure.message.contains(word), failure.message)
            }
        }
    }

    // MARK: - O que sai junto com a versão

    private func infoPlist() throws -> [String: Any] {
        let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Resources/Info.plist")
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
    }

    /// Subir a versão e esquecer as novidades mostraria, depois de atualizar, o texto da
    /// versão anterior.
    func test_whatsNewBelongsToTheVersionBeingShipped() throws {
        XCTAssertEqual(WhatsNew.version, try infoPlist()["CFBundleShortVersionString"] as? String)
        XCTAssertFalse(WhatsNew.lines.isEmpty)
    }

    /// O menu cresce para caber este texto: comprido, o rodapé sairia de uma tela de notebook.
    func test_whatsNewIsShort() {
        defer { AppLanguage.current = .automatic() }
        for language in AppLanguage.allCases {
            AppLanguage.current = language
            XCTAssertLessThanOrEqual(WhatsNew.lines.count, 6)
            for line in WhatsNew.lines { XCTAssertLessThanOrEqual(line.count, 90, line) }
        }
    }

    /// Sem uma destas chaves o app ainda abre e ainda procura, só que instala o que vier:
    /// o defeito não aparece em lugar nenhum.
    func test_onlySignedUpdatesAreAccepted() throws {
        let info = try infoPlist()
        let key = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(info["SUPublicEDKey"] as? String)))
        XCTAssertEqual(key.count, 32, "uma chave Ed25519 tem 32 bytes")
        XCTAssertEqual(URL(string: try XCTUnwrap(info["SUFeedURL"] as? String))?.scheme, "https")
        for lock in ["SUVerifyUpdateBeforeExtraction", "SURequireSignedFeed", "SURequireFeedBundleIdentifier"] {
            XCTAssertEqual(info[lock] as? Bool, true, lock)
        }
    }
}

import XCTest
@testable import OkTally

final class CursorCLISessionReaderTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func test_readsAccessTokenFromAuthJSON() throws {
        let path = dir.appendingPathComponent("auth.json")
        try Data(#"{"accessToken":"cli-token","refreshToken":"cli-token"}"#.utf8).write(to: path)
        XCTAssertEqual(CursorCLISessionReader(path: path.path).readAccessToken(), "cli-token")
    }

    func test_nilWhenFileMissingOrMalformed() throws {
        XCTAssertNil(CursorCLISessionReader(path: dir.appendingPathComponent("nope.json").path).readAccessToken())
        let path = dir.appendingPathComponent("auth.json")
        try Data("not json".utf8).write(to: path)
        XCTAssertNil(CursorCLISessionReader(path: path.path).readAccessToken())
        try Data(#"{"accessToken":""}"#.utf8).write(to: path)
        XCTAssertNil(CursorCLISessionReader(path: path.path).readAccessToken())
    }
}

final class CursorSessionSourceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func jwt(sub: String = "google-oauth2|user_A", expiresIn: TimeInterval) -> String {
        AccountEmailResolverTests.makeJWT([
            "sub": sub,
            "exp": now.addingTimeInterval(expiresIn).timeIntervalSince1970
        ])
    }

    private func source(ide: String?, cli: String?) -> CursorSessionSource {
        let ideReader = FakeCursorTokenReading()
        ideReader.tokenToReturn = ide
        let cliReader = FakeCursorTokenReading()
        cliReader.tokenToReturn = cli
        return CursorSessionSource(ide: ideReader, cli: cliReader, now: { self.now })
    }

    func test_prefersIDESessionWhileValid() {
        let ide = jwt(expiresIn: 3600)
        let cli = jwt(expiresIn: 30 * 86400)
        XCTAssertEqual(source(ide: ide, cli: cli).readAccessToken(), ide)
    }

    /// O caso de 2026-12-15: Cursor fechado, sessão do IDE (~25h) vencida, CLI válida.
    func test_fallsBackToCLISessionWhenIDESessionExpired() {
        let cli = jwt(expiresIn: 30 * 86400)
        XCTAssertEqual(source(ide: jwt(expiresIn: -60), cli: cli).readAccessToken(), cli)
    }

    func test_treatsSessionAboutToExpireAsExpired() {
        let cli = jwt(expiresIn: 30 * 86400)
        XCTAssertEqual(source(ide: jwt(expiresIn: 30), cli: cli).readAccessToken(), cli)
    }

    /// Nunca mostrar os números de OUTRA conta só porque o CLI está logado nela.
    func test_ignoresCLISessionOfAnotherAccount() {
        let ide = jwt(sub: "google-oauth2|user_A", expiresIn: -60)
        let cli = jwt(sub: "google-oauth2|user_B", expiresIn: 30 * 86400)
        XCTAssertEqual(source(ide: ide, cli: cli).readAccessToken(), ide)
    }

    func test_usesCLISessionWhenIDEHasNoSession() {
        let cli = jwt(expiresIn: 30 * 86400)
        let source = source(ide: nil, cli: cli)
        XCTAssertEqual(source.readAccessToken(), cli)
        XCTAssertTrue(source.hasCredential())
    }

    func test_keepsExpiredIDESessionWhenCLIAlsoExpired() {
        // A chamada devolve 401 → "sessão expirou", a mensagem certa nesse caso.
        let ide = jwt(expiresIn: -60)
        XCTAssertEqual(source(ide: ide, cli: jwt(expiresIn: -60)).readAccessToken(), ide)
    }

    func test_opaqueTokensAreUsedAsIs() {
        XCTAssertEqual(source(ide: "opaque", cli: nil).readAccessToken(), "opaque")
        XCTAssertFalse(source(ide: nil, cli: nil).hasCredential())
        XCTAssertNil(source(ide: nil, cli: nil).readAccessToken())
    }
}

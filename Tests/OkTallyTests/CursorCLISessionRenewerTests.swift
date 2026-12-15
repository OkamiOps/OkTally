import XCTest
@testable import OkTally

final class CursorCLISessionRenewerTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86400
    private var dir: URL!
    private var path: String { dir.appendingPathComponent("auth.json").path }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    /// Sessão legada de 60 dias emitida `age` antes de `now`.
    private func session(age: TimeInterval, sub: String = "google-oauth2|user_A") -> String {
        let issued = now.addingTimeInterval(-age)
        return AccountEmailResolverTests.makeJWT([
            "sub": sub,
            "type": "session",
            "time": issued.timeIntervalSince1970,
            "exp": issued.addingTimeInterval(60 * day).timeIntervalSince1970
        ])
    }

    private func writeAuth(_ json: [String: Any]) throws {
        try JSONSerialization.data(withJSONObject: json).write(to: URL(fileURLWithPath: path))
    }

    private func readAuth() throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
    }

    private final class Server {
        var response: (Data, Int) = (Data(), 500)
        private(set) var bodies: [[String: Any]] = []
        func post(_ body: Data) async throws -> (Data, Int) {
            bodies.append((try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:])
            return response
        }
    }

    private func renewer(_ server: Server) -> CursorCLISessionRenewer {
        CursorCLISessionRenewer(path: path, now: { self.now }, post: server.post)
    }

    func test_renewsSessionPastHalfItsLifetimeAndWritesItBack() async throws {
        let old = session(age: 40 * day)
        let fresh = session(age: 0)
        try writeAuth(["accessToken": old, "refreshToken": old, "selectedModel": "kept"])
        let server = Server()
        server.response = (try JSONSerialization.data(withJSONObject: [
            "access_token": fresh, "id_token": "x", "shouldLogout": false
        ]), 200)

        let outcome = await renewer(server).renewIfNeeded()

        XCTAssertEqual(outcome, .renewed)
        XCTAssertEqual(server.bodies.first?["grant_type"] as? String, "refresh_token")
        XCTAssertEqual(server.bodies.first?["client_id"] as? String, "cli")
        XCTAssertEqual(server.bodies.first?["refresh_token"] as? String, old)
        let stored = try readAuth()
        XCTAssertEqual(stored["accessToken"] as? String, fresh)
        // Sessão legada: sem refresh_token na resposta, o próprio token novo renova (igual ao CLI).
        XCTAssertEqual(stored["refreshToken"] as? String, fresh)
        XCTAssertEqual(stored["selectedModel"] as? String, "kept")
        let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
    }

    func test_keepsReturnedRefreshTokenWhenServerSendsOne() async throws {
        let old = session(age: 40 * day)
        try writeAuth(["accessToken": old, "refreshToken": old])
        let server = Server()
        server.response = (try JSONSerialization.data(withJSONObject: [
            "access_token": session(age: 0), "refresh_token": "rt-new"
        ]), 200)

        _ = await renewer(server).renewIfNeeded()

        XCTAssertEqual(try readAuth()["refreshToken"] as? String, "rt-new")
    }

    func test_leavesYoungSessionAlone() async throws {
        let young = session(age: 10 * day)
        try writeAuth(["accessToken": young, "refreshToken": young])
        let server = Server()

        let outcome = await renewer(server).renewIfNeeded()

        XCTAssertEqual(outcome, .notDue)
        XCTAssertTrue(server.bodies.isEmpty)
    }

    func test_noFileMeansNothingToDo() async {
        let server = Server()
        let outcome = await renewer(server).renewIfNeeded()
        XCTAssertEqual(outcome, .noSession)
        XCTAssertTrue(server.bodies.isEmpty)
    }

    /// Sessão convertida para DPoP só renova com a chave do dispositivo do CLI.
    func test_skipsDPoPBoundSessions() async throws {
        try writeAuth(["accessToken": session(age: 40 * day), "refreshToken": "session_rt_abc"])
        let server = Server()
        let outcome = await renewer(server).renewIfNeeded()
        XCTAssertEqual(outcome, .unsupported)
        XCTAssertTrue(server.bodies.isEmpty)
    }

    /// `shouldLogout` não apaga nada: o arquivo é do CLI, não do OkTally.
    func test_signedOutAnswerDoesNotTouchTheFile() async throws {
        let old = session(age: 40 * day)
        try writeAuth(["accessToken": old, "refreshToken": old])
        let server = Server()
        server.response = (try JSONSerialization.data(withJSONObject: [
            "access_token": "", "id_token": "", "shouldLogout": true
        ]), 200)

        let outcome = await renewer(server).renewIfNeeded()

        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(try readAuth()["accessToken"] as? String, old)
    }

    func test_failureIsNotRetriedUntilBackoffPasses() async throws {
        let old = session(age: 40 * day)
        try writeAuth(["accessToken": old, "refreshToken": old])
        let server = Server()
        server.response = (Data("oops".utf8), 503)
        var clock = now
        let renewer = CursorCLISessionRenewer(path: path, now: { clock }, post: server.post)

        _ = await renewer.renewIfNeeded()
        let second = await renewer.renewIfNeeded()
        XCTAssertEqual(second, .backingOff)
        XCTAssertEqual(server.bodies.count, 1)

        clock = now.addingTimeInterval(2 * 3600)
        _ = await renewer.renewIfNeeded()
        XCTAssertEqual(server.bodies.count, 2)
    }

    /// Se o CLI renovou enquanto a chamada estava no ar, a sessão dele prevalece.
    func test_doesNotOverwriteSessionTheCLIReplacedMeanwhile() async throws {
        let old = session(age: 40 * day)
        try writeAuth(["accessToken": old, "refreshToken": old])
        let fromCLI = session(age: 0, sub: "google-oauth2|user_A") + "cli"
        let server = Server()
        server.response = (try JSONSerialization.data(withJSONObject: ["access_token": session(age: 0)]), 200)
        let path = self.path
        let renewer = CursorCLISessionRenewer(path: path, now: { self.now }, post: { body in
            try JSONSerialization.data(withJSONObject: ["accessToken": fromCLI, "refreshToken": fromCLI])
                .write(to: URL(fileURLWithPath: path))
            return try await server.post(body)
        })

        let outcome = await renewer.renewIfNeeded()

        XCTAssertEqual(outcome, .replacedMeanwhile)
        XCTAssertEqual(try readAuth()["accessToken"] as? String, fromCLI)
    }
}

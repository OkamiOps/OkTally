import CryptoKit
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

    /// Token emitido `age` antes de `now`, com vida `lifetime`. `time` vai como texto, igual ao Cursor.
    private func token(age: TimeInterval, lifetime: TimeInterval = 60 * 86400, sub: String = "google-oauth2|user_A") -> String {
        let issued = now.addingTimeInterval(-age)
        return AccountEmailResolverTests.makeJWT([
            "sub": sub,
            "type": "session",
            "time": String(Int(issued.timeIntervalSince1970)),
            "exp": issued.addingTimeInterval(lifetime).timeIntervalSince1970
        ])
    }

    private func writeAuth(_ json: [String: Any]) throws {
        try JSONSerialization.data(withJSONObject: json).write(to: URL(fileURLWithPath: path))
    }

    private func readAuth() throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
    }

    private final class Server {
        var responses: [CursorCLISessionRenewer.Response] = []
        private(set) var bodies: [[String: Any]] = []
        private(set) var headers: [[String: String]] = []
        func post(_ body: Data, _ headers: [String: String]) async throws -> CursorCLISessionRenewer.Response {
            bodies.append((try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:])
            self.headers.append(headers)
            return responses.count > 1 ? responses.removeFirst() : responses.first ?? .init(data: Data(), status: 500, date: nil)
        }
        func reply(_ json: [String: Any], status: Int = 200, date: String? = nil) {
            responses.append(.init(data: try! JSONSerialization.data(withJSONObject: json), status: status, date: date))
        }
    }

    private func renewer(_ server: Server, clock: (() -> Date)? = nil) -> CursorCLISessionRenewer {
        CursorCLISessionRenewer(store: CursorCLIFileStore(path: path), now: clock ?? { self.now }, post: server.post)
    }

    // MARK: Legada

    func test_renewsLegacySessionPastHalfItsLifetimeAndWritesItBack() async throws {
        let old = token(age: 40 * day)
        let fresh = token(age: 0)
        try writeAuth(["accessToken": old, "refreshToken": old, "selectedModel": "kept"])
        let server = Server()
        server.reply(["access_token": fresh, "id_token": "x", "shouldLogout": false])

        let outcome = await renewer(server).renewIfNeeded()

        XCTAssertEqual(outcome, .renewed)
        XCTAssertEqual(server.bodies.first?["grant_type"] as? String, "refresh_token")
        XCTAssertEqual(server.bodies.first?["client_id"] as? String, "cli")
        XCTAssertEqual(server.bodies.first?["refresh_token"] as? String, old)
        XCTAssertNil(server.headers.first?["DPoP"])
        let stored = try readAuth()
        XCTAssertEqual(stored["accessToken"] as? String, fresh)
        XCTAssertEqual(stored["refreshToken"] as? String, fresh)
        XCTAssertEqual(stored["selectedModel"] as? String, "kept")
        let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
    }

    func test_leavesYoungSessionAloneAndDoesNotRecheckRightAway() async throws {
        let young = token(age: 10 * day)
        try writeAuth(["accessToken": young, "refreshToken": young])
        let server = Server()
        let renewer = renewer(server)

        let first = await renewer.renewIfNeeded()
        let second = await renewer.renewIfNeeded()

        XCTAssertEqual(first, .notDue)
        XCTAssertEqual(second, .backingOff)
        XCTAssertTrue(server.bodies.isEmpty)
    }

    func test_noFileMeansNothingToDo() async {
        let server = Server()
        let outcome = await renewer(server).renewIfNeeded()
        XCTAssertEqual(outcome, .noSession)
        XCTAssertTrue(server.bodies.isEmpty)
    }

    /// `shouldLogout` não apaga nada: os dados são do CLI, não do OkTally.
    func test_signedOutAnswerDoesNotTouchTheFile() async throws {
        let old = token(age: 40 * day)
        try writeAuth(["accessToken": old, "refreshToken": old])
        let server = Server()
        server.reply(["access_token": "", "id_token": "", "shouldLogout": true])

        let outcome = await renewer(server).renewIfNeeded()

        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(try readAuth()["accessToken"] as? String, old)
    }

    func test_failureIsNotRetriedUntilBackoffPasses() async throws {
        let old = token(age: 40 * day)
        try writeAuth(["accessToken": old, "refreshToken": old])
        let server = Server()
        server.responses = [.init(data: Data("oops".utf8), status: 503, date: nil)]
        var clock = now
        let renewer = renewer(server, clock: { clock })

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
        let old = token(age: 40 * day)
        try writeAuth(["accessToken": old, "refreshToken": old])
        let fromCLI = token(age: 0) + "cli"
        let server = Server()
        server.reply(["access_token": token(age: 0)])
        let path = self.path
        let renewer = CursorCLISessionRenewer(store: CursorCLIFileStore(path: path), now: { self.now }, post: { body, headers in
            try JSONSerialization.data(withJSONObject: ["accessToken": fromCLI, "refreshToken": fromCLI])
                .write(to: URL(fileURLWithPath: path))
            return try await server.post(body, headers)
        })

        let outcome = await renewer.renewIfNeeded()

        XCTAssertEqual(outcome, .replacedMeanwhile)
        XCTAssertEqual(try readAuth()["accessToken"] as? String, fromCLI)
    }

    // MARK: DPoP

    private func dpopSession(accessAge: TimeInterval, key: P256.Signing.PrivateKey) throws {
        try writeAuth([
            "accessToken": token(age: accessAge, lifetime: 25 * 3600),
            "refreshToken": "session_rt_old",
            "dpopKey": CursorDPoPTests.serialize(key)
        ])
    }

    private func verifyProof(_ proof: String?, signedBy key: P256.Signing.PrivateKey) throws -> [String: Any] {
        let parts = try XCTUnwrap(proof).split(separator: ".").map(String.init)
        let signature = try P256.Signing.ECDSASignature(rawRepresentation: XCTUnwrap(Base64URL.decode(parts[2])))
        XCTAssertTrue(key.publicKey.isValidSignature(signature, for: Data("\(parts[0]).\(parts[1])".utf8)))
        return try JSONSerialization.jsonObject(with: XCTUnwrap(Base64URL.decode(parts[1]))) as! [String: Any]
    }

    func test_renewsDPoPSessionWithAProofAndStoresTheRotatedRefreshToken() async throws {
        let key = P256.Signing.PrivateKey()
        try dpopSession(accessAge: 13 * 3600, key: key)
        let fresh = token(age: 0, lifetime: 25 * 3600)
        let server = Server()
        server.reply(["access_token": fresh, "refresh_token": "session_rt_new", "token_type": "DPoP"])

        let outcome = await renewer(server).renewIfNeeded()

        XCTAssertEqual(outcome, .renewed)
        XCTAssertEqual(server.bodies.first?["refresh_token"] as? String, "session_rt_old")
        let claims = try verifyProof(server.headers.first?["DPoP"], signedBy: key)
        XCTAssertEqual(claims["htu"] as? String, "https://api2.cursor.sh/oauth/token")
        XCTAssertEqual(claims["htm"] as? String, "POST")
        XCTAssertEqual(claims["iat"] as? Int, Int(now.timeIntervalSince1970))
        let stored = try readAuth()
        XCTAssertEqual(stored["accessToken"] as? String, fresh)
        XCTAssertEqual(stored["refreshToken"] as? String, "session_rt_new")
        XCTAssertNotNil(stored["dpopKey"] as? String, "a chave do CLI fica intacta")
    }

    func test_dpopSessionWithinFirstHalfOfAccessTokenIsLeftAlone() async throws {
        try dpopSession(accessAge: 2 * 3600, key: P256.Signing.PrivateKey())
        let server = Server()
        let outcome = await renewer(server).renewIfNeeded()
        XCTAssertEqual(outcome, .notDue)
        XCTAssertTrue(server.bodies.isEmpty)
    }

    func test_keepsCurrentDPoPRefreshTokenWhenServerDoesNotRotate() async throws {
        try dpopSession(accessAge: 20 * 3600, key: P256.Signing.PrivateKey())
        let server = Server()
        server.reply(["access_token": token(age: 0, lifetime: 25 * 3600)])

        _ = await renewer(server).renewIfNeeded()

        XCTAssertEqual(try readAuth()["refreshToken"] as? String, "session_rt_old")
    }

    /// Relógio do Mac fora: o CLI refaz a prova na hora do servidor (cabeçalho `Date`).
    func test_retriesOnceWithServerTimeWhenProofIsRejectedForClockSkew() async throws {
        let key = P256.Signing.PrivateKey()
        try dpopSession(accessAge: 20 * 3600, key: key)
        let server = Server()
        let serverNow = now.addingTimeInterval(600)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        server.reply(["error": "invalid_dpop_proof"], status: 401, date: formatter.string(from: serverNow))
        server.reply(["access_token": token(age: 0, lifetime: 25 * 3600), "refresh_token": "session_rt_new"])

        let outcome = await renewer(server).renewIfNeeded()

        XCTAssertEqual(outcome, .renewed)
        XCTAssertEqual(server.headers.count, 2)
        let retried = try verifyProof(server.headers.last?["DPoP"], signedBy: key)
        XCTAssertEqual(retried["iat"] as? Int, Int(serverNow.timeIntervalSince1970))
    }

    /// Sem a chave (ou chave de hardware) não há como provar posse: não tenta.
    func test_skipsDPoPSessionWithoutAUsableKey() async throws {
        try writeAuth(["accessToken": token(age: 20 * 3600, lifetime: 25 * 3600), "refreshToken": "session_rt_old"])
        let server = Server()
        let outcome = await renewer(server).renewIfNeeded()
        XCTAssertEqual(outcome, .unsupported)
        XCTAssertTrue(server.bodies.isEmpty)
    }
}

final class CursorCLIKeychainStoreTests: XCTestCase {
    /// Simula o `/usr/bin/security`: `find-generic-password … -w` e `-i` com `add-generic-password … -U`.
    private final class FakeSecurity: SecurityCommandRunning {
        var items: [String: String] = [:]
        var ignoreWrites = false
        private(set) var calls: [[String]] = []
        private(set) var stdins: [String] = []

        func run(_ arguments: [String], stdin: String?) -> (status: Int32, stdout: String) {
            calls.append(arguments)
            if arguments.first == "find-generic-password" {
                XCTAssertEqual(arguments[2], "cursor-user")
                guard let value = items[arguments[4]] else { return (44, "") }
                return (0, value + "\n")
            }
            if arguments == ["-i"], let stdin {
                stdins.append(stdin)
                guard !ignoreWrites else { return (0, "") }
                for line in stdin.split(separator: "\n") {
                    let parts = line.split(separator: " ").map(String.init)
                    guard parts.first == "add-generic-password",
                          let s = parts.firstIndex(of: "-s"), let w = parts.firstIndex(of: "-w") else { continue }
                    items[parts[s + 1]] = parts[w + 1]
                }
                return (0, "")
            }
            return (1, "")
        }
    }

    func test_readsTheCLISessionItems() {
        let security = FakeSecurity()
        security.items = ["cursor-access-token": "a1", "cursor-refresh-token": "session_rt_1", "cursor-dpop-key": "k"]
        let store = CursorCLIKeychainStore(runner: security)
        XCTAssertEqual(store.read(), CursorCLISession(accessToken: "a1", refreshToken: "session_rt_1", dpopKey: "k"))
        XCTAssertEqual(store.readAccessToken(), "a1")
    }

    func test_noSessionWhenItemsMissing() {
        let store = CursorCLIKeychainStore(runner: FakeSecurity())
        XCTAssertNil(store.read())
        XCTAssertNil(store.readAccessToken())
    }

    func test_replaceWritesRefreshThenAccessOverStdinAndVerifies() {
        let security = FakeSecurity()
        security.items = ["cursor-access-token": "old", "cursor-refresh-token": "old"]
        let store = CursorCLIKeychainStore(runner: security)

        XCTAssertTrue(store.replace(expectedRefreshToken: "old", accessToken: "new.a-1", refreshToken: "new.a-1"))

        XCTAssertEqual(security.items["cursor-access-token"], "new.a-1")
        XCTAssertEqual(security.items["cursor-refresh-token"], "new.a-1")
        let script = security.stdins.first ?? ""
        XCTAssertLessThan(
            script.range(of: "cursor-refresh-token")!.lowerBound, script.range(of: "cursor-access-token")!.lowerBound
        )
        XCTAssertFalse(security.calls.contains { $0.contains("new.a-1") }, "token nunca vai na linha de comando")
    }

    func test_replaceRefusesWhenCLIChangedTheSession() {
        let security = FakeSecurity()
        security.items = ["cursor-access-token": "cli", "cursor-refresh-token": "cli"]
        let store = CursorCLIKeychainStore(runner: security)
        XCTAssertFalse(store.replace(expectedRefreshToken: "old", accessToken: "new", refreshToken: "new"))
        XCTAssertTrue(security.stdins.isEmpty)
        XCTAssertEqual(security.items["cursor-access-token"], "cli")
    }

    func test_replaceReportsFailureWhenWriteDidNotLand() {
        let security = FakeSecurity()
        security.items = ["cursor-access-token": "old", "cursor-refresh-token": "old"]
        security.ignoreWrites = true
        XCTAssertFalse(CursorCLIKeychainStore(runner: security).replace(
            expectedRefreshToken: "old", accessToken: "new", refreshToken: "new"
        ))
    }

    func test_replaceRejectsTokensThatCouldInjectCommands() {
        let security = FakeSecurity()
        security.items = ["cursor-access-token": "old", "cursor-refresh-token": "old"]
        let store = CursorCLIKeychainStore(runner: security)
        XCTAssertFalse(store.replace(expectedRefreshToken: "old", accessToken: "x\ndelete-keychain", refreshToken: "y"))
        XCTAssertTrue(security.stdins.isEmpty)
    }
}

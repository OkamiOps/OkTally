// Tests/OkTallyTests/CursorUsageProviderTests.swift
import XCTest
import GRDB
@testable import OkTally

final class CursorTokenReaderTests: XCTestCase {
    private func makeFixtureDB(withToken token: String?) throws -> String {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".vscdb").path
        let db = try DatabaseQueue(path: path)
        try db.write { db in
            try db.execute(sql: "CREATE TABLE ItemTable (key TEXT PRIMARY KEY, value BLOB)")
            if let token {
                try db.execute(sql: "INSERT INTO ItemTable (key, value) VALUES (?, ?)", arguments: ["cursorAuth/accessToken", token])
            }
        }
        return path
    }

    func test_readAccessToken_returnsStoredValue() throws {
        let path = try makeFixtureDB(withToken: "cursor-token-123")
        XCTAssertEqual(CursorTokenReader(dbPath: path).readAccessToken(), "cursor-token-123")
    }

    /// Ao vivo em 2026-12-12: o `state.vscdb` do Cursor é WAL e, com o Cursor FECHADO, não
    /// existem `-wal`/`-shm`. A abertura somente-leitura do GRDB falha nesse estado
    /// (SQLite error 14) e o Cursor virava "não detectado" até o IDE ser reaberto.
    func test_readAccessToken_walDatabaseClosedByCursor_stillReadable() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let path = dir.appendingPathComponent("state.vscdb").path
        do {
            let db = try DatabaseQueue(path: path)
            try db.writeWithoutTransaction { db in
                try db.execute(sql: "PRAGMA journal_mode = WAL")
                try db.execute(sql: "CREATE TABLE ItemTable (key TEXT PRIMARY KEY, value BLOB)")
                try db.execute(sql: "INSERT INTO ItemTable (key, value) VALUES (?, ?)",
                               arguments: ["cursorAuth/accessToken", "wal-token"])
            }
            try db.writeWithoutTransaction { try $0.execute(sql: "PRAGMA wal_checkpoint(TRUNCATE)") }
            try db.close()
        }
        // O Cursor (Electron/SQLite sem persist-WAL) apaga os auxiliares ao sair.
        try? FileManager.default.removeItem(atPath: path + "-wal")
        try? FileManager.default.removeItem(atPath: path + "-shm")
        XCTAssertFalse(FileManager.default.fileExists(atPath: path + "-shm"), "pré-condição: Cursor fechado")

        let reader = CursorTokenReader(dbPath: path)
        XCTAssertTrue(reader.hasCredential())
        XCTAssertEqual(reader.readAccessToken(), "wal-token")
        // Nunca escrevemos no banco do Cursor: o conteúdo continua o mesmo.
        let check = try DatabaseQueue(path: path)
        XCTAssertEqual(try check.read { try String.fetchOne($0, sql: "SELECT value FROM ItemTable") }, "wal-token")
    }

    func test_readAccessToken_nilWhenRowMissing() throws {
        let path = try makeFixtureDB(withToken: nil)
        XCTAssertNil(CursorTokenReader(dbPath: path).readAccessToken())
    }

    func test_readAccessToken_nilWhenFileMissing() {
        XCTAssertNil(CursorTokenReader(dbPath: "/nonexistent/state.vscdb").readAccessToken())
    }

    func test_readAccessToken_nilWhenTableMissing() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".vscdb").path
        _ = try DatabaseQueue(path: path) // create an empty, valid SQLite file with no ItemTable
        XCTAssertNil(CursorTokenReader(dbPath: path).readAccessToken())
    }

    func test_readAccessToken_readsBlobValue() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".vscdb").path
        let db = try DatabaseQueue(path: path)
        try db.write { db in
            try db.execute(sql: "CREATE TABLE ItemTable (key TEXT PRIMARY KEY, value BLOB)")
            try db.execute(
                sql: "INSERT INTO ItemTable (key, value) VALUES (?, ?)",
                arguments: ["cursorAuth/accessToken", Data("blob-token-456".utf8)]
            )
        }
        XCTAssertEqual(CursorTokenReader(dbPath: path).readAccessToken(), "blob-token-456")
    }

    // Cursor 3.27+ cifra o token em repouso com o safeStorage do Electron. Vetor gerado
    // com openssl: PBKDF2-SHA1("test-password", "saltysalt", 1003) → AES-128-CBC, IV de
    // 16 espaços, prefixo "v10".
    private let encryptedToken = "cursor-safe-storage:v1:djEwaTKn8QSpJ4aIH7pIsFHxMWdeVpGH4Q7X7hMfDsr+cpE="

    func test_readAccessToken_decryptsSafeStorageToken() throws {
        let path = try makeFixtureDB(withToken: encryptedToken)
        let reader = CursorTokenReader(dbPath: path, safeStoragePassword: { "test-password" })
        XCTAssertEqual(reader.readAccessToken(), "header.payload.signature")
    }

    func test_readAccessToken_nilWhenSafeStoragePasswordUnavailable() throws {
        let path = try makeFixtureDB(withToken: encryptedToken)
        let reader = CursorTokenReader(dbPath: path, safeStoragePassword: { nil })
        XCTAssertNil(reader.readAccessToken())
    }

    func test_readAccessToken_nilWhenSafeStoragePasswordWrong() throws {
        let path = try makeFixtureDB(withToken: encryptedToken)
        let reader = CursorTokenReader(dbPath: path, safeStoragePassword: { "wrong" })
        XCTAssertNil(reader.readAccessToken())
    }

    func test_hasCredential_doesNotTouchKeychainForEncryptedToken() throws {
        let path = try makeFixtureDB(withToken: encryptedToken)
        var keychainReads = 0
        let reader = CursorTokenReader(dbPath: path, safeStoragePassword: { keychainReads += 1; return nil })
        XCTAssertTrue(reader.hasCredential())
        XCTAssertEqual(keychainReads, 0)
    }

    func test_readAccessToken_usesCachedTokenWhenDatabaseBecomesUnreadable() throws {
        let path = try makeFixtureDB(withToken: encryptedToken)
        let reader = CursorTokenReader(dbPath: path, safeStoragePassword: { "test-password" })
        XCTAssertEqual(reader.readAccessToken(), "header.payload.signature")

        try Data("not sqlite".utf8).write(to: URL(fileURLWithPath: path))
        XCTAssertEqual(reader.readAccessToken(), "header.payload.signature")
        XCTAssertTrue(reader.hasCredential())
    }

    func test_readAccessToken_doesNotAskKeychainAgainWhileSameEncryptedTokenIsCached() throws {
        let path = try makeFixtureDB(withToken: encryptedToken)
        var keychainReads = 0
        var password: String? = "test-password"
        let reader = CursorTokenReader(dbPath: path, safeStoragePassword: { keychainReads += 1; return password })
        XCTAssertEqual(reader.readAccessToken(), "header.payload.signature")
        password = nil

        XCTAssertEqual(reader.readAccessToken(), "header.payload.signature")
        XCTAssertEqual(reader.readAccessToken(), "header.payload.signature")
        XCTAssertEqual(keychainReads, 1)
    }

    func test_readAccessToken_reportsUnreadableWhenDecryptFailsWithoutCache() throws {
        let path = try makeFixtureDB(withToken: encryptedToken)
        let reader = CursorTokenReader(dbPath: path, safeStoragePassword: { nil })
        XCTAssertNil(reader.readAccessToken())
        XCTAssertEqual(reader.unavailableError() as? CursorUsageError, .sessionUnreadable)
    }

    func test_readAccessToken_cachesSafeStoragePassword() throws {
        let path = try makeFixtureDB(withToken: encryptedToken)
        var keychainReads = 0
        let reader = CursorTokenReader(dbPath: path, safeStoragePassword: { keychainReads += 1; return "test-password" })
        _ = reader.readAccessToken()
        _ = reader.readAccessToken()
        XCTAssertEqual(keychainReads, 1)
    }
}

final class FakeCursorTokenReading: CursorTokenReading {
    var tokenToReturn: String?
    func readAccessToken() -> String? { tokenToReturn }
}

final class FakeCursorUsageFetching: CursorUsageFetching {
    var responseToReturn: CursorUsageResponse!
    var receivedAccessToken: String?
    func fetchUsage(accessToken: String) async throws -> CursorUsageResponse {
        receivedAccessToken = accessToken
        return responseToReturn
    }
}

final class CursorUsageProviderTests: XCTestCase {
    private func makeResponse(
        totalSpend: Double? = 25423,
        remaining: Double? = nil,
        limit: Double = 2000,
        totalPercentUsed: Double = 73.68985507246377
    ) -> CursorUsageResponse {
        CursorUsageResponse(
            billingCycleStart: "1783750752000",
            billingCycleEnd: "1786429152000",
            planUsage: .init(
                totalSpend: totalSpend,
                remaining: remaining,
                limit: limit,
                totalPercentUsed: totalPercentUsed
            )
        )
    }

    func test_isAuthenticated_reflectsTokenPresence() async {
        let reader = FakeCursorTokenReading()
        reader.tokenToReturn = "tok"
        let provider = CursorUsageProvider(tokenReader: reader, client: FakeCursorUsageFetching())
        let authenticated = await provider.isAuthenticated()
        XCTAssertTrue(authenticated)

        let unauthenticatedReader = FakeCursorTokenReading()
        let unauthenticatedProvider = CursorUsageProvider(tokenReader: unauthenticatedReader, client: FakeCursorUsageFetching())
        let notAuthenticated = await unauthenticatedProvider.isAuthenticated()
        XCTAssertFalse(notAuthenticated)
    }

    func test_fetchSnapshot_notDetected_whenNoToken() async {
        let reader = FakeCursorTokenReading()
        let provider = CursorUsageProvider(tokenReader: reader, client: FakeCursorUsageFetching())

        do {
            _ = try await provider.fetchSnapshot()
            XCTFail("expected to throw")
        } catch CursorUsageError.notDetected {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func test_fetchSnapshot_computesRemainingCreditBalance() async throws {
        let reader = FakeCursorTokenReading()
        reader.tokenToReturn = "session-token"
        let fetcher = FakeCursorUsageFetching()
        fetcher.responseToReturn = makeResponse()
        let provider = CursorUsageProvider(tokenReader: reader, client: fetcher)

        let snapshot = try await provider.fetchSnapshot()

        XCTAssertEqual(snapshot.providerId, "cursor")
        XCTAssertEqual(fetcher.receivedAccessToken, "session-token")
        XCTAssertEqual(snapshot.quotas.count, 2)
        guard case .creditBalance(let remaining, let currency) = snapshot.quotas.first(where: { $0.label == "balance" })?.shape else {
            return XCTFail("expected creditBalance shape")
        }
        // limit (2000c) - totalSpend (25423c) = -23423c = -$234.23
        XCTAssertEqual(remaining, Decimal(string: "-234.23")!)
        XCTAssertEqual(currency, "USD")
        XCTAssertNil(snapshot.quotas.first(where: { $0.label == "balance" })?.renewalCadence)
    }

    func test_fetchSnapshot_emitsPercentWindow_fromTotalPercentUsedAndBillingCycleEnd() async throws {
        let reader = FakeCursorTokenReading()
        reader.tokenToReturn = "session-token"
        let fetcher = FakeCursorUsageFetching()
        fetcher.responseToReturn = makeResponse(totalPercentUsed: 73.68985507246377)
        let provider = CursorUsageProvider(tokenReader: reader, client: fetcher)

        let snapshot = try await provider.fetchSnapshot()

        guard case .periodicCounter(let used, let limit, let resetAt) = snapshot.quotas.first(where: { $0.label == "percent" })?.shape else {
            return XCTFail("expected periodicCounter shape")
        }
        XCTAssertEqual(used, 73.68985507246377)
        XCTAssertEqual(limit, 100)
        XCTAssertEqual(resetAt, Date(timeIntervalSince1970: 1786429152))
        XCTAssertEqual(snapshot.quotas.first(where: { $0.label == "percent" })?.renewalCadence, .monthly)
    }

    func test_fetchSnapshot_fallsBackToRemaining_whenTotalSpendAbsent() async throws {
        let reader = FakeCursorTokenReading()
        reader.tokenToReturn = "session-token"
        let fetcher = FakeCursorUsageFetching()
        fetcher.responseToReturn = makeResponse(totalSpend: nil, remaining: 40000, limit: 40000, totalPercentUsed: 0)
        let provider = CursorUsageProvider(tokenReader: reader, client: fetcher)

        let snapshot = try await provider.fetchSnapshot()

        guard case .creditBalance(let remaining, _) = snapshot.quotas.first(where: { $0.label == "balance" })?.shape else {
            return XCTFail("expected creditBalance shape")
        }
        XCTAssertEqual(remaining, Decimal(400))
    }

    func test_fetchSnapshot_omitsBalanceWindow_whenNeitherSpendNorRemainingPresent() async throws {
        let reader = FakeCursorTokenReading()
        reader.tokenToReturn = "session-token"
        let fetcher = FakeCursorUsageFetching()
        fetcher.responseToReturn = makeResponse(totalSpend: nil, remaining: nil)
        let provider = CursorUsageProvider(tokenReader: reader, client: fetcher)

        let snapshot = try await provider.fetchSnapshot()

        XCTAssertNil(snapshot.quotas.first(where: { $0.label == "balance" }))
        XCTAssertNotNil(snapshot.quotas.first(where: { $0.label == "percent" }))
    }

    /// Schema observed live on 2026-08-17: Cursor dropped `totalSpend` from `planUsage`
    /// (the same way it dropped `bonusSpend` between 08-07 and 08-12) and now reports the
    /// pool via `remaining`. The decoder must survive this, or the whole provider fails
    /// and the app freezes on the last persisted snapshot.
    func test_apiClient_decodesFixtureWithoutTotalSpend() async throws {
        let fixtureURL = Bundle.module.url(forResource: "cursor_usage_response_no_total_spend", withExtension: "json", subdirectory: "Fixtures")!
        let data = try Data(contentsOf: fixtureURL)
        let url = URL(string: "https://api2.cursor.sh/aiserver.v1.DashboardService/GetCurrentPeriodUsage")!
        URLProtocolStub.stubResponses[url] = (data, 200)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: config)

        let client = CursorUsageAPIClient(session: session)
        let response = try await client.fetchUsage(accessToken: "session-token")

        XCTAssertEqual(response.billingCycleEnd, "1789579610000")
        XCTAssertEqual(response.planUsage.limit, 40000)
        XCTAssertEqual(response.planUsage.totalPercentUsed, 0)
    }

    func test_apiClient_decodesFixture() async throws {
        let fixtureURL = Bundle.module.url(forResource: "cursor_usage_response", withExtension: "json", subdirectory: "Fixtures")!
        let data = try Data(contentsOf: fixtureURL)
        let url = URL(string: "https://api2.cursor.sh/aiserver.v1.DashboardService/GetCurrentPeriodUsage")!
        URLProtocolStub.stubResponses[url] = (data, 200)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: config)

        let client = CursorUsageAPIClient(session: session)
        let response = try await client.fetchUsage(accessToken: "session-token")

        XCTAssertEqual(response.billingCycleStart, "1783750752000")
        XCTAssertEqual(response.billingCycleEnd, "1786429152000")
        XCTAssertEqual(response.planUsage.totalSpend, 25423)
        XCTAssertEqual(response.planUsage.limit, 2000)
        XCTAssertEqual(response.planUsage.totalPercentUsed, 73.68985507246377)
    }
    func test_responseParser_derivesPercentFromRemainingAndLimitWhenPercentDisappears() throws {
        let json = #"{"billingCycleEnd":1786429152000,"planUsage":{"remaining":"3000","limit":4000,"totalSpend":null}}"#
        let response = try CursorUsageResponse(data: Data(json.utf8))
        XCTAssertEqual(response.billingCycleEnd, "1786429152000")
        XCTAssertEqual(response.planUsage.totalPercentUsed, 25, accuracy: 0.0001)
        XCTAssertEqual(response.planUsage.remaining, 3000)
        XCTAssertEqual(response.planUsage.limit, 4000)
    }

    func test_responseParser_acceptsWrappedSnakeCasePlanUsage() throws {
        let json = #"{"response":{"plan_usage":{"total_percent_used":"42.5"},"billing_cycle_end":"1786429152000"}}"#
        let response = try CursorUsageResponse(data: Data(json.utf8))
        XCTAssertEqual(response.planUsage.totalPercentUsed, 42.5, accuracy: 0.0001)
        XCTAssertEqual(response.billingCycleEnd, "1786429152000")
    }

    func test_responseParser_rejectsPayloadWithoutAnyUsablePercentOrBalance() {
        XCTAssertThrowsError(try CursorUsageResponse(data: Data(#"{"planUsage":{"limit":4000}}"#.utf8))) { error in
            guard case .malformedResponse("Cursor") = error as? ProviderAPIError else {
                return XCTFail("unexpected error: \(error)")
            }
        }
    }

    func test_responseParser_derivesPercentFromSpendAndLimitWhenPercentAndRemainingDisappear() throws {
        let json = #"{"billingCycleEnd":"1786429152000","planUsage":{"totalSpend":1000,"limit":4000}}"#
        let response = try CursorUsageResponse(data: Data(json.utf8))
        XCTAssertEqual(response.planUsage.totalPercentUsed, 25, accuracy: 0.0001)
    }

}

import XCTest
@testable import OkTally

final class KiroUsageProviderTests: XCTestCase {
    private let profileArn = "arn:aws:codewhisperer:us-east-1:123456789012:profile/work-profile"
    private let usageURL = URL(string: "https://management.us-east-1.kiro.dev/Get-Usage-Limits?profileArn=arn:aws:codewhisperer:us-east-1:123456789012:profile/work-profile&origin=KIRO_CLI&isEmailRequired=true")!
    private let oidcURL = URL(string: "https://oidc.us-east-1.amazonaws.com/token")!

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: configuration)
    }

    private func token(access: String = "active-access", refresh: String? = "refresh", expiresAt: Date? = .distantFuture) -> OAuthToken {
        OAuthToken(accessToken: access, refreshToken: refresh, expiresAt: expiresAt, extra: [
            "profileArn": profileArn,
            "region": "us-east-1",
            "clientId": "test-client",
            "clientSecret": "redacted-test-secret",
            "startURL": "https://d-123.awsapps.com/start",
            "profileName": "Work",
            "authMethod": "oidc"
        ])
    }

    private let validUsage = #"""
    {
      "usageBreakdownList": [
        {
          "resourceType": "MONTHLY_CREDITS",
          "displayName": "Kiro credits",
          "currentUsage": 7249,
          "currentUsageWithPrecision": 7249.42,
          "usageLimit": 10000,
          "usageLimitWithPrecision": 10000,
          "nextDateReset": 1798761600
        }
      ],
      "subscriptionInfo": { "subscriptionTitle": "KIRO POWER" }
    }
    """#

    override func tearDown() {
        URLProtocolStub.stubResponses = [:]
        URLProtocolStub.stubQueues = [:]
        URLProtocolStub.resetRequestCounts()
        super.tearDown()
    }

    func test_mapsIndependentMonthlyPreciseQuotaAndPlan() async throws {
        let store = InMemoryTokenStore()
        try store.save(token(), providerId: "kiro#abc123")
        URLProtocolStub.stubResponses[usageURL] = (Data(validUsage.utf8), 200)
        let provider = KiroUsageProvider(instanceId: "kiro#abc123", tokenStore: store, session: makeSession())

        let snapshot = try await provider.fetchSnapshot()

        XCTAssertEqual(snapshot.planLabel, "KIRO POWER")
        let quota = try XCTUnwrap(snapshot.quotas.first)
        XCTAssertEqual(quota.label, "Kiro credits")
        guard case .periodicCounter(let used, let limit, let resetAt) = quota.shape else {
            return XCTFail("expected periodic monthly counter")
        }
        XCTAssertEqual(used, 7249.42, accuracy: 0.000_001)
        XCTAssertEqual(limit, 10_000, accuracy: 0.000_001)
        XCTAssertEqual(resetAt, Date(timeIntervalSince1970: 1_798_761_600))
        XCTAssertEqual(quota.renewalCadence, .monthly)
        XCTAssertEqual(URLProtocolStub.lastAuthorization(for: usageURL), "Bearer active-access")
    }

    func test_expiredCredentialRefreshesRotatesAndPreservesProviderScopedCopy() async throws {
        let store = InMemoryTokenStore()
        let expired = token(access: "expired-access", refresh: "old-refresh", expiresAt: .distantPast)
        try store.save(expired, providerId: "kiro#abc123")
        URLProtocolStub.stubResponses[oidcURL] = (Data(#"{"accessToken":"fresh-access","refreshToken":"rotated-refresh","expiresIn":3600}"#.utf8), 200)
        URLProtocolStub.stubResponses[usageURL] = (Data(validUsage.utf8), 200)
        let provider = KiroUsageProvider(instanceId: "kiro#abc123", tokenStore: store, session: makeSession())

        _ = try await provider.fetchSnapshot()

        let saved = try XCTUnwrap(store.load(providerId: "kiro#abc123"))
        XCTAssertEqual(saved.accessToken, "fresh-access")
        XCTAssertEqual(saved.refreshToken, "rotated-refresh")
        XCTAssertEqual(saved.extra["profileArn"], profileArn)
        XCTAssertEqual(URLProtocolStub.lastAuthorization(for: usageURL), "Bearer fresh-access")
        XCTAssertEqual(URLProtocolStub.requestCount(for: oidcURL), 1)
    }

    func test_401ForcesExactlyOneRefreshThenRetriesUsage() async throws {
        let store = InMemoryTokenStore()
        try store.save(token(), providerId: "kiro#abc123")
        URLProtocolStub.stubResponses[oidcURL] = (Data(#"{"accessToken":"forced-fresh","expiresIn":3600}"#.utf8), 200)
        URLProtocolStub.stubQueues[usageURL] = [(Data(), 401), (Data(validUsage.utf8), 200)]
        let provider = KiroUsageProvider(instanceId: "kiro#abc123", tokenStore: store, session: makeSession())

        _ = try await provider.fetchSnapshot()

        XCTAssertEqual(URLProtocolStub.requestCount(for: usageURL), 2)
        XCTAssertEqual(URLProtocolStub.requestCount(for: oidcURL), 1)
        XCTAssertEqual(store.load(providerId: "kiro#abc123")?.refreshToken, "refresh")
    }

    func test_invalidToken403RefreshesAndRetriesOnce() async throws {
        let store = InMemoryTokenStore()
        try store.save(token(), providerId: "kiro#abc123")
        URLProtocolStub.stubResponses[oidcURL] = (Data(#"{"accessToken":"forced-fresh","expiresIn":3600}"#.utf8), 200)
        URLProtocolStub.stubQueues[usageURL] = [(Data(#"{"message":"Invalid token","reason":null}"#.utf8), 403), (Data(validUsage.utf8), 200)]
        let provider = KiroUsageProvider(instanceId: "kiro#abc123", tokenStore: store, session: makeSession())
        let snapshot = try await provider.fetchSnapshot()
        XCTAssertFalse(snapshot.quotas.isEmpty)
        XCTAssertEqual(URLProtocolStub.requestCount(for: usageURL), 2)
        XCTAssertEqual(URLProtocolStub.requestCount(for: oidcURL), 1)
        XCTAssertEqual(URLProtocolStub.lastAuthorization(for: usageURL), "Bearer forced-fresh")
    }

    func test_repeatedInvalidToken403RequestsReconnectWithoutLoop() async throws {
        let store = InMemoryTokenStore()
        try store.save(token(), providerId: "kiro#abc123")
        URLProtocolStub.stubResponses[oidcURL] = (Data(#"{"accessToken":"still-rejected","expiresIn":3600}"#.utf8), 200)
        URLProtocolStub.stubResponses[usageURL] = (Data(#"{"message":"Invalid token","reason":null}"#.utf8), 403)
        let provider = KiroUsageProvider(instanceId: "kiro#abc123", tokenStore: store, session: makeSession())
        do { _ = try await provider.fetchSnapshot(); XCTFail("expected reconnect") }
        catch { XCTAssertEqual(ProviderErrorPresentation.classify(error), .needsReauth) }
        XCTAssertEqual(URLProtocolStub.requestCount(for: oidcURL), 1)
        XCTAssertEqual(URLProtocolStub.requestCount(for: usageURL), 2)
    }

    func test_permissionDenied403DoesNotRefreshCredential() async throws {
        let store = InMemoryTokenStore()
        try store.save(token(), providerId: "kiro#abc123")
        URLProtocolStub.stubResponses[usageURL] = (Data(#"{"message":"Access denied"}"#.utf8), 403)
        let provider = KiroUsageProvider(instanceId: "kiro#abc123", tokenStore: store, session: makeSession())
        do { _ = try await provider.fetchSnapshot(); XCTFail("expected permission error") }
        catch { XCTAssertEqual(ProviderErrorPresentation.classify(error), .error) }
        XCTAssertEqual(URLProtocolStub.requestCount(for: oidcURL), 0)
        XCTAssertEqual(store.load(providerId: "kiro#abc123")?.accessToken, "active-access")
    }

    func test_missingValidQuotaIsAnErrorRatherThanFabricatedPercentage() async throws {
        let store = InMemoryTokenStore()
        try store.save(token(), providerId: "kiro#abc123")
        URLProtocolStub.stubResponses[usageURL] = (Data(#"{"usageBreakdownList":[{"displayName":"Credits","currentUsage":0,"usageLimit":0,"nextDateReset":1798761600}]}"#.utf8), 200)
        let provider = KiroUsageProvider(instanceId: "kiro#abc123", tokenStore: store, session: makeSession())

        do {
            _ = try await provider.fetchSnapshot()
            XCTFail("expected malformed usage payload")
        } catch let error as ProviderAPIError {
            guard case .malformedResponse(let name) = error else { return XCTFail("unexpected provider error") }
            XCTAssertEqual(name, "Kiro")
        }
    }

    func test_refreshNeverRewritesCredentialReplacedWhileRequestWasInFlight() async throws {
        let original = token(access: "expired-access", refresh: "old-refresh", expiresAt: .distantPast)
        let replacement = token(access: "new-login-access", refresh: "new-login-refresh", expiresAt: .distantFuture)
        let store = ReplacingTokenStore(original: original, replacement: replacement)
        URLProtocolStub.stubResponses[oidcURL] = (Data(#"{"accessToken":"stale-refresh-result","refreshToken":"stale-rotated","expiresIn":3600}"#.utf8), 200)
        URLProtocolStub.stubResponses[usageURL] = (Data(validUsage.utf8), 200)
        let provider = KiroUsageProvider(instanceId: "kiro#abc123", tokenStore: store, session: makeSession())

        do {
            _ = try await provider.fetchSnapshot()
            XCTFail("replaced credentials must cancel the old fetch")
        } catch is CancellationError { }

        XCTAssertEqual(URLProtocolStub.requestCount(for: usageURL), 0)
        XCTAssertEqual(store.saveCount, 0)
        XCTAssertEqual(store.current, replacement)
    }
}

/// Simula logout/relogin entre a leitura do token expirado e o retorno do endpoint de
/// refresh. A implementação não deve sobrescrever esse login novo com resposta antiga.
private final class ReplacingTokenStore: TokenStoring {
    private let original: OAuthToken
    let replacement: OAuthToken
    private var loadCount = 0
    private(set) var current: OAuthToken
    private(set) var saveCount = 0

    init(original: OAuthToken, replacement: OAuthToken) {
        self.original = original
        self.replacement = replacement
        self.current = replacement
    }

    func save(_ token: OAuthToken, providerId: String) throws {
        saveCount += 1
        current = token
    }

    func load(providerId: String) -> OAuthToken? {
        loadCount += 1
        return loadCount == 1 ? original : replacement
    }

    func delete(providerId: String) throws {
        current = OAuthToken(accessToken: "", refreshToken: nil, expiresAt: nil, extra: [:])
    }
}

// MARK: - Retomada automática a partir das sessões locais do Kiro (2026-12-12)

private struct FakeKiroLocalSessions: KiroSessionReading {
    var ide: KiroCLISession?
    var cli: KiroCLISession?
    func readCLISession() throws -> KiroCLISession {
        guard let cli else { throw KiroSessionReaderError.cliSessionNotFound }
        return cli
    }
    func readIDESession() throws -> KiroCLISession {
        guard let ide else { throw KiroSessionReaderError.ideSessionNotFound }
        return ide
    }
}

final class KiroAutoAdoptionTests: XCTestCase {
    private let profileArn = "arn:aws:codewhisperer:us-east-1:123456789012:profile/work-profile"
    private let usageURL = URL(string: "https://management.us-east-1.kiro.dev/Get-Usage-Limits?profileArn=arn:aws:codewhisperer:us-east-1:123456789012:profile/work-profile&origin=KIRO_CLI&isEmailRequired=true")!
    private let oidcURL = URL(string: "https://oidc.us-east-1.amazonaws.com/token")!
    private let usage = #"{"usageBreakdownList":[{"displayName":"Kiro credits","currentUsage":10,"usageLimit":100,"nextDateReset":1798761600}],"userInfo":{"userId":"user-1","email":"a@b.c"}}"#

    override func tearDown() {
        URLProtocolStub.stubResponses = [:]
        URLProtocolStub.stubQueues = [:]
        URLProtocolStub.resetRequestCounts()
        super.tearDown()
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: configuration)
    }

    /// Cópia do OkTally cujo registro OIDC venceu — o estado real de 2026-12-09.
    private func deadCopy(userId: String = "user-1") -> OAuthToken {
        OAuthToken(accessToken: "old-access", refreshToken: "old-refresh", expiresAt: Date(timeIntervalSince1970: 1), extra: [
            "profileArn": profileArn, "region": "us-east-1", "clientId": "old-client",
            "clientSecret": "old-secret", "authMethod": "oidc", "userId": userId, "profileName": "Work",
            "clientSecretExpiresAt": "1000"
        ])
    }

    private func local(access: String, client: String, profile: String? = nil) -> KiroCLISession {
        KiroCLISession(accessToken: access, refreshToken: "new-refresh", expiresAt: .distantFuture,
                       oidcRegion: "us-east-1", startURL: nil, clientId: client, clientSecret: "new-secret",
                       clientSecretExpiresAt: Date().addingTimeInterval(86_400 * 90),
                       profileArn: profile ?? profileArn, profileName: "KiroProfile")
    }

    func test_expiredRegistration_adoptsFreshIDESessionWithoutUserAction() async throws {
        let store = InMemoryTokenStore()
        try store.save(deadCopy(), providerId: "kiro")
        URLProtocolStub.stubResponses[usageURL] = (Data(usage.utf8), 200)
        let provider = KiroUsageProvider(tokenStore: store, session: makeSession(),
                                         localSessions: FakeKiroLocalSessions(ide: local(access: "ide-access", client: "ide-client")))

        let snapshot = try await provider.fetchSnapshot()

        XCTAssertEqual(snapshot.quotas.count, 1)
        XCTAssertEqual(URLProtocolStub.lastAuthorization(for: usageURL), "Bearer ide-access")
        XCTAssertEqual(URLProtocolStub.requestCount(for: oidcURL), 0, "registro vencido não tenta refresh")
        let saved = try XCTUnwrap(store.load(providerId: "kiro"))
        XCTAssertEqual(saved.extra["clientId"], "ide-client")
        XCTAssertEqual(saved.extra["userId"], "user-1")
        XCTAssertEqual(saved.extra["profileName"], "Work", "o nome da conta não muda")
    }

    func test_refreshFailure_adoptsCLISession() async throws {
        let store = InMemoryTokenStore()
        var copy = deadCopy()
        copy = OAuthToken(accessToken: copy.accessToken, refreshToken: copy.refreshToken, expiresAt: copy.expiresAt,
                          extra: copy.extra.filter { $0.key != "clientSecretExpiresAt" })
        try store.save(copy, providerId: "kiro")
        URLProtocolStub.stubResponses[oidcURL] = (Data(#"{"error":"invalid_client"}"#.utf8), 400)
        URLProtocolStub.stubResponses[usageURL] = (Data(usage.utf8), 200)
        let provider = KiroUsageProvider(tokenStore: store, session: makeSession(),
                                         localSessions: FakeKiroLocalSessions(cli: local(access: "cli-access", client: "cli-client")))

        _ = try await provider.fetchSnapshot()

        XCTAssertEqual(store.load(providerId: "kiro")?.extra["clientId"], "cli-client")
    }

    func test_noValidLocalSession_explainsToSignInToKiro() async throws {
        let store = InMemoryTokenStore()
        try store.save(deadCopy(), providerId: "kiro")
        let other = local(access: "x", client: "c", profile: "arn:aws:codewhisperer:us-east-1:999999999999:profile/other")
        let provider = KiroUsageProvider(tokenStore: store, session: makeSession(),
                                         localSessions: FakeKiroLocalSessions(ide: other))
        do {
            _ = try await provider.fetchSnapshot(); XCTFail("esperava localSessionExpired")
        } catch {
            XCTAssertEqual(error as? KiroUsageError, .localSessionExpired)
            XCTAssertEqual(ProviderErrorPresentation.classify(error), .dependencyUnavailable)
        }
        XCTAssertEqual(store.load(providerId: "kiro"), deadCopy(), "nada é gravado")
    }

    func test_sessionOfAnotherPersonOnSameProfile_isNotAdopted() async throws {
        let store = InMemoryTokenStore()
        try store.save(deadCopy(userId: "someone-else"), providerId: "kiro")
        URLProtocolStub.stubResponses[usageURL] = (Data(usage.utf8), 200)
        let provider = KiroUsageProvider(tokenStore: store, session: makeSession(),
                                         localSessions: FakeKiroLocalSessions(ide: local(access: "ide-access", client: "ide-client")))
        do {
            _ = try await provider.fetchSnapshot(); XCTFail("não pode adotar sessão de outra pessoa")
        } catch {
            XCTAssertEqual(error as? KiroUsageError, .otherAccountSignedIn)
        }
        XCTAssertEqual(store.load(providerId: "kiro")?.extra["clientId"], "old-client")
    }

    // MARK: - De quem é a sessão do Kiro CLI

    func test_signedInUser_onlyAsks() async throws {
        URLProtocolStub.stubResponses[usageURL] = (Data(usage.utf8), 200)
        let live = KiroSessionImporter(reader: FakeKiroLocalSessions(cli: local(access: "cli-access", client: "c")), session: makeSession())
        let user = await live.signedInUser()
        XCTAssertEqual(user.map { KiroAccountImport.identity(from: $0) }?.identityKey, "\(profileArn)|user:user-1")
        XCTAssertNil(user?.refreshToken)

        let base = local(access: "old", client: "c")
        let expired = KiroCLISession(accessToken: base.accessToken, refreshToken: base.refreshToken, expiresAt: Date(timeIntervalSince1970: 1),
                                     oidcRegion: base.oidcRegion, startURL: nil, clientId: base.clientId, clientSecret: base.clientSecret,
                                     clientSecretExpiresAt: base.clientSecretExpiresAt, profileArn: base.profileArn, profileName: nil)
        let unknown = await KiroSessionImporter(reader: FakeKiroLocalSessions(cli: expired), session: makeSession()).signedInUser()
        XCTAssertNil(unknown)
        XCTAssertEqual(URLProtocolStub.requestCount(for: oidcURL), 0, "o refresh token é do Kiro")
    }
}

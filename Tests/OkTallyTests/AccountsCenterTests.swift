import XCTest
@testable import OkTally

@MainActor
final class AccountsCenterTests: XCTestCase {
    private struct Bench {
        let env: AccountEnrollmentTests.EnrollmentEnv
        let center: AccountsCenter
        let preferences: PreferencesStore
    }

    private let token = OAuthToken(accessToken: "t", refreshToken: nil, expiresAt: nil, extra: [:])

    private func bench(_ existing: [AccountInstance] = [], signedIn: [String] = [], readyHere: Set<AccountKind> = [], local: [LocalLogin] = []) throws -> Bench {
        let env = AccountEnrollmentTests.EnrollmentEnv(existing: existing)
        for id in signedIn { try env.tokens.save(token, providerId: id) }
        let preferences = PreferencesStore(store: UserDefaults.forTest(), secretStore: FakeSecretStore())
        var services = AccountsCenter.Services.forTest(preferences: preferences, tokens: env.tokens, readyHere: readyHere)
        services.localLogins = { local }
        return Bench(env: env, center: AccountsCenter(appModel: env.model, services: services), preferences: preferences)
    }

    // MARK: - Adicionar

    func testAnEmptyAccountIsFilledBeforeAnotherIsCreated() throws {
        let center = try bench().center
        XCTAssertEqual(center.add(.claude), "claude")
        XCTAssertNil(center.draft)
    }

    func testASecondAccountStartsAsADraft() throws {
        let center = try bench(signedIn: ["claude"]).center, id = center.add(.claude)
        XCTAssertTrue(id.hasPrefix("claude#"))
        XCTAssertEqual(center.draft?.id, id)
        XCTAssertFalse(center.appModel.accounts.contains { $0.id == id }, "só entra na lista depois do login")
        center.cancelDraft()
        XCTAssertNil(center.draft)
        XCTAssertNil(center.appModel.activeDraftId)
    }

    /// A conta que lê o Cursor deste Mac ignora um login feito aqui.
    func testALoginMadeHereNeverGoesToTheAccountThatReadsAnApp() throws {
        for kind in [AccountKind.cursor, .antigravity] {
            XCTAssertTrue(try bench().center.add(kind).hasPrefix(kind.rawValue + "#"), kind.rawValue)
        }
    }

    func testKindsWithASingleAccountAreTakenOnceConnected() throws {
        XCTAssertFalse(try bench().center.isTaken(.devin))
        XCTAssertTrue(try bench(readyHere: [.devin]).center.isTaken(.devin))
        XCTAssertFalse(try bench(signedIn: ["claude"]).center.isTaken(.claude), "o Claude aceita uma segunda")
    }

    func testWhatWasPastedIsRecognized() {
        XCTAssertEqual(AccountsCenter.kind(ofKey: " sk-or-v1-abc "), .openrouter)
        XCTAssertNil(AccountsCenter.kind(ofKey: "sk-abc"), "vários provedores usam este começo")
        XCTAssertTrue(AccountsCenter.looksLikeKey("sk-abc"))
        XCTAssertFalse(AccountsCenter.looksLikeKey("OpenRouter"))
        XCTAssertFalse(AccountsCenter.looksLikeKey("Kimi Code"))
    }

    // MARK: - Logins deste Mac

    func testOnlyLoginsThatAreNotConnectedYetAreOffered() async throws {
        let local = [LocalLogin(kind: .claude, source: "Claude Code"), LocalLogin(kind: .kiro, source: "Kiro CLI", identity: "perfil")]
        func offered(_ bench: Bench) async -> [AccountKind] {
            bench.center.findLocalLogins()
            for _ in 0..<50 where bench.center.localLogins.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }
            return bench.center.localLogins.map(\.kind)
        }
        let fresh = await offered(try bench(local: local))
        XCTAssertEqual(fresh, [.claude, .kiro])
        let withClaude = await offered(try bench(signedIn: ["claude"], local: local))
        XCTAssertEqual(withClaude, [.kiro])
        let withKiro = await offered(try bench([AccountInstance(id: "kiro#aaaaaa", kind: .kiro, identityKey: "perfil|alguem")], local: local))
        XCTAssertEqual(withKiro, [.claude])
    }

    // MARK: - Sair

    func testSigningOutOnlyExistsWhereTheLoginIsOurs() throws {
        let center = try bench(signedIn: ["claude"], readyHere: [.antigravity, .devin]).center
        XCTAssertTrue(center.canSignOut("claude"))
        XCTAssertFalse(center.canSignOut("codex"), "não há login")
        for id in ["cursor", "antigravity", "devin"] { XCTAssertFalse(center.canSignOut(id), "\(id) é de outro app") }
        center.signOut("claude")
        XCTAssertFalse(center.isConnected("claude"))
        XCTAssertFalse(center.canSignOut("claude"))
    }

    func testTheCursorSpeaksForItsGrokBot() throws {
        let center = try bench().center
        XCTAssertTrue(center.isConnected("cursor-grokbot"))
        XCTAssertFalse(center.canSignOut("cursor-grokbot"))
    }

    // MARK: - Chaves

    func testAKeyThatCannotBeTestedIsSavedRightAway() throws {
        let bench = try bench(), center = bench.center
        XCTAssertFalse(center.canTestKey("openrouter"))
        XCTAssertTrue(center.canTestKey("deepseek"))
        center.keys["openrouter"] = " sk-or-v1-abc "
        XCTAssertTrue(center.hasNewKey("openrouter"))
        center.saveKey("openrouter")
        XCTAssertEqual(bench.preferences.apiKey(instanceId: "openrouter"), "sk-or-v1-abc")
        XCTAssertTrue(center.isConnected("openrouter"))
        XCTAssertFalse(center.hasNewKey("openrouter"))
        XCTAssertEqual(center.finished?.id, "openrouter", "a tela abre a conta")
        XCTAssertFalse(center.canSignOut("openrouter"), "a chave tem o seu próprio botão")
        center.removeKey("openrouter")
        XCTAssertFalse(center.hasSavedKey("openrouter"))
        XCTAssertFalse(center.isConnected("openrouter"))
    }

    // MARK: - Desistir

    func testGivingUpLeavesNothingBehind() throws {
        let center = try bench().center
        center.signIn("claude")
        XCTAssertTrue(center.isSigningIn("claude"))
        XCTAssertNotNil(center.claudeSessions["claude"])
        center.cancel("claude")
        XCTAssertFalse(center.isSigningIn("claude"))
        XCTAssertNil(center.messages["claude"])
        XCTAssertNil(center.pastedCodes["claude"])
    }
}

@MainActor
final class AccountsScreenTests: XCTestCase {
    func testTheTitleOnlySaysAllGoodWhenItIs() {
        XCTAssertEqual(AccountsScreen.title(0, broken: 0), L("Nenhuma conta ligada ainda."))
        XCTAssertEqual(AccountsScreen.title(1, broken: 0), L("Uma conta, em dia."))
        XCTAssertEqual(AccountsScreen.title(1, broken: 1), L("Uma conta, e ela precisa de você."))
        XCTAssertEqual(AccountsScreen.title(5, broken: 0), LF("%d contas, todas em dia.", 5))
        XCTAssertEqual(AccountsScreen.title(5, broken: 1), LF("%d contas, uma precisa de você.", 5))
        XCTAssertEqual(AccountsScreen.title(5, broken: 2), LF("%d contas, %d precisam de você.", 5, 2))
        XCTAssertEqual(AccountsScreen.title(1, broken: 0, quiet: 1), L("Uma conta, sem leitura agora."))
        XCTAssertEqual(AccountsScreen.title(5, broken: 0, quiet: 1), LF("%d contas, uma sem leitura agora.", 5))
        XCTAssertEqual(AccountsScreen.title(5, broken: 0, quiet: 3), LF("%d contas, %d sem leitura agora.", 5, 3))
        XCTAssertEqual(AccountsScreen.title(5, broken: 1, quiet: 3), LF("%d contas, uma precisa de você.", 5), "o que depende da pessoa vem antes")
    }

    func testAnAccountThatSignedOutIsNotCalledConnected() {
        var lane = AccountLane(id: "devin", name: "Devin", kind: .devin)
        XCTAssertEqual(AccountConnection.sentence(lane), LF("Conectada: %@.", L("lida do Devin CLI")))
        lane.state = .signedOut(since: Date())
        XCTAssertEqual(AccountConnection.sentence(lane), L("Sem login") + ".")
    }

    func testAnOldReadingIsNotAllGood() {
        var lane = AccountLane(id: "mimo", name: "MiMo", kind: .mimo)
        for (state, quiet) in [(AccountLane.State.fine, false), (.waiting, false), (.silent, false), (.failed, true), (.stale(since: Date()), true), (.signedOut(since: nil), false)] {
            lane.state = state
            XCTAssertEqual(lane.isQuiet, quiet, "\(state)")
        }
    }
}

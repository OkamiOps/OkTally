import XCTest
@testable import OkTally

@MainActor
final class KiroSwitchTests: XCTestCase {
    private func token(_ user: String) -> OAuthToken {
        OAuthToken(accessToken: "t", refreshToken: nil, expiresAt: nil, extra: ["profileArn": "perfil", "userId": user, "email": "\(user)@x.com"])
    }

    private func bench(_ key: String?, signedIn user: String?, defaults: UserDefaults = .forTest()) -> (AppModel, KiroSwitch) {
        let model = AccountEnrollmentTests.EnrollmentEnv(existing: [AccountInstance(id: "kiro", kind: .kiro, identityKey: key)]).model
        let token = user.map(token)
        return (model, KiroSwitch(appModel: model, defaults: defaults) { token })
    }

    /// O caso real: duas pessoas da mesma organização, e a sessão antiga ainda valendo.
    func testAnotherUserOfTheSameProfileIsNoticed() async {
        let (model, kiro) = bench("perfil|user:ana", signedIn: "bia")
        await kiro.check()
        XCTAssertEqual(kiro.other?.email, "bia@x.com")
        XCTAssertTrue(kiro.isAsking)
        model.commitAccount(AccountInstance(id: "kiro#abc123", kind: .kiro, identityKey: "perfil|user:bia"))
        XCTAssertNil(kiro.other, "já foi adicionada")
        XCTAssertFalse(kiro.isAsking)
    }

    func testNothingIsSaidWithoutBeingSure() async {
        for (key, user) in [("perfil|user:ana", "ana"), ("perfil|email:ana@x.com", "ana"), (nil, "bia"), ("perfil|user:ana", nil)] as [(String?, String?)] {
            let (model, kiro) = bench(key, signedIn: user)
            await kiro.check()
            XCTAssertTrue(model.accounts.contains { $0.id == "kiro" && $0.identityKey == key })
            XCTAssertNil(kiro.other, "\(key ?? "-") / \(user ?? "-")")
        }
    }

    func testNotNowLastsButTheAccountCanStillBeAdded() async {
        let defaults = UserDefaults.forTest()
        let (firstModel, first) = bench("perfil|user:ana", signedIn: "bia", defaults: defaults)
        await first.check()
        XCTAssertTrue(first.isAsking)
        first.dismiss()
        XCTAssertFalse(first.isAsking)
        let (secondModel, again) = bench("perfil|user:ana", signedIn: "bia", defaults: defaults)
        await again.check()
        XCTAssertFalse(again.isAsking)
        XCTAssertNotNil(again.other)
        withExtendedLifetime((firstModel, secondModel)) {}
    }

    func testAddAccountOffersTheOtherUser() async {
        let (model, kiro) = bench("perfil|user:ana", signedIn: "bia")
        model.kiroSwitch = kiro
        var services = AccountsCenter.Services.forTest()
        services.localLogins = { [LocalLogin(kind: .kiro, source: "Kiro CLI", identity: "perfil")] }
        let center = AccountsCenter(appModel: model, services: services)
        center.findLocalLogins()
        for _ in 0..<100 where center.localLogins.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(center.localLogins.map(\.kind), [.kiro])
    }
}

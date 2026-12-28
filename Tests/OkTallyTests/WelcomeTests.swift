import XCTest
@testable import OkTally

@MainActor
final class WelcomeTests: XCTestCase {
    func test_whoAlreadyUsedTheApp_neverSeesIt_andTheAnswerSticks() async throws {
        let defaults = UserDefaults.forTest()
        XCTAssertFalse(AppModel.forTest(defaults: defaults).isWelcoming)

        PreferencesStore(store: defaults, secretStore: FakeSecretStore()).isWelcoming = true
        let model = try await DemoData.model(defaults: defaults)
        XCTAssertTrue(model.isWelcoming)

        model.finishWelcome(leaving: ["claude"])

        XCTAssertFalse(model.isWelcoming)
        XCTAssertFalse(model.isShown("claude"))
        XCTAssertEqual(model.display.island.picks, ["codex", "codex#aaaaaa"], "as duas primeiras que ficaram")
        XCTAssertFalse(PreferencesStore(store: defaults, secretStore: FakeSecretStore()).isWelcoming)
    }

    func test_withNothingFound_theIslandStaysAutomatic() {
        let model = AppModel.forTest()
        model.isWelcoming = true
        model.finishWelcome(leaving: [])
        XCTAssertEqual(model.display.island.picks, [SurfaceSetup.worst])
    }
}

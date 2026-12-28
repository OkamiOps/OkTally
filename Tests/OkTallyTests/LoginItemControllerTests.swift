import XCTest
@testable import OkTally

@MainActor
final class LoginItemControllerTests: XCTestCase {
    /// O registro do macOS, com o que ele responderia.
    private final class FakeLoginItem: LoginItem {
        var state: LoginItemState = .off
        var stateAfterTurningOn: LoginItemState = .on
        var error: Error?
        private(set) var openedSettings = 0

        func turnOn() throws {
            if error == nil || stateAfterTurningOn == .needsApproval { state = stateAfterTurningOn }
            if let error { throw error }
        }
        func turnOff() throws { state = .off }
        func openSystemSettings() { openedSettings += 1 }
    }

    private let defaults = UserDefaults.forTest()
    private let item = FakeLoginItem()
    private func makeController() -> LoginItemController { LoginItemController(item: item, defaults: defaults) }

    // MARK: - A pergunta no menu

    func test_asksOnce_andNotNowIsRemembered() {
        let first = makeController()
        XCTAssertTrue(first.isAsking)

        first.answer(false)

        XCTAssertFalse(first.isAsking)
        XCTAssertEqual(item.state, .off)
        XCTAssertFalse(makeController().isAsking, "depois de reabrir o app também não")
    }

    func test_yes_turnsItOn() {
        let controller = makeController()

        controller.answer(true)

        XCTAssertEqual(item.state, .on)
        XCTAssertEqual(controller.state, .on)
        XCTAssertFalse(controller.isAsking)
    }

    func test_neverAsksWhoAlreadyHasIt_evenIfTheyTurnItOffLater() {
        item.state = .on
        let controller = makeController()
        XCTAssertFalse(controller.isAsking)

        controller.set(false)

        XCTAssertEqual(item.state, .off)
        XCTAssertFalse(controller.isAsking, "acabou de escolher nas Preferências")
        XCTAssertFalse(makeController().isAsking)
    }

    // MARK: - Quando o macOS não deixa

    func test_blockedInSystemSettings_takesYouThere() {
        item.stateAfterTurningOn = .needsApproval
        item.error = NSError(domain: "SMAppServiceErrorDomain", code: 1)
        let controller = makeController()

        controller.set(true)

        XCTAssertEqual(controller.state, .needsApproval)
        XCTAssertNil(controller.failure, "a tela já diz o que fazer")
        XCTAssertEqual(item.openedSettings, 1)
    }

    func test_refusal_isShownAndGoesAwayWhenItWorks() {
        struct Refused: LocalizedError { var errorDescription: String? { "Operation not permitted" } }
        item.error = Refused()
        let controller = makeController()
        controller.set(true)
        XCTAssertEqual(controller.state, .off)
        XCTAssertEqual(controller.failure, "Operation not permitted")

        item.error = nil
        controller.set(true)
        XCTAssertNil(controller.failure)
    }

    func test_changesMadeInSystemSettings_showUp() {
        let controller = makeController()
        item.state = .on

        controller.refresh()

        XCTAssertEqual(controller.state, .on)
        XCTAssertFalse(controller.isAsking)
    }

    // MARK: - De onde faz sentido abrir no login

    func test_onlyFromAPlaceThatWillStillExistAtTheNextLogin() {
        XCTAssertTrue(SystemLoginItem.canStay(bundleAt: URL(filePath: "/Applications/OkTally.app")))
        XCTAssertFalse(SystemLoginItem.canStay(bundleAt: URL(filePath: "/Users/x/OkTally/.build/OkTally.app")))
        XCTAssertFalse(SystemLoginItem.canStay(bundleAt: URL(filePath: "/Users/x/OkTally/.build/debug")))
        // O .dmg aberto e a cópia de quarentena são volumes só de leitura, como este.
        XCTAssertFalse(SystemLoginItem.canStay(bundleAt: URL(filePath: "/System/Applications/Calculator.app")))
    }
}

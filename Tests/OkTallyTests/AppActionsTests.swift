import XCTest
@testable import OkTally

@MainActor
final class AppActionsTests: XCTestCase {
    /// O menu ficaria por cima da janela que ele acabou de abrir.
    func testEveryActionOfAMenuClosesItFirst() {
        var log: [String] = []
        let actions = AppActions(openWindow: { log.append($0.rawValue) }, signIn: { log.append($0) }, addAccount: { log.append("add") }, addKiro: { log.append("kiro") })
            .closing { log.append("close") }
        actions.openWindow(.usage)
        actions.signIn("codex")
        actions.addAccount()
        actions.addKiro()
        XCTAssertEqual(log, ["close", "usage", "close", "codex", "close", "add", "close", "kiro"])
    }
}

import XCTest
@testable import OkTally

final class AccountRemovalTests: XCTestCase {

    func test_canRemove_rules() {
        XCTAssertFalse(AccountRemoval.canRemove("cursor"))
        XCTAssertFalse(AccountRemoval.canRemove("antigravity"))
        XCTAssertFalse(AccountRemoval.canRemove("copilot"))
        XCTAssertFalse(AccountRemoval.canRemove("mimo"))
        XCTAssertTrue(AccountRemoval.canRemove("claude"))
        XCTAssertTrue(AccountRemoval.canRemove("openrouter"))
        XCTAssertTrue(AccountRemoval.canRemove("cursor#abc123"))
        XCTAssertFalse(AccountRemoval.canRemove("cursor-grokbot#abc123")) // segue o Cursor dele
        XCTAssertFalse(AccountRemoval.canRemove("ghost"))
    }

    /// Só sai o que pode voltar: OpenCode não aceita conta nova (decisão do dono), então a
    /// legada não pode ser removida — senão sumiria para sempre.
    func test_canRemove_legacyOfNonAddableKindIsRefused() {
        XCTAssertFalse(AccountKind.addableKinds.contains(.opencode))
        XCTAssertFalse(AccountRemoval.canRemove("opencode"))
        for kind in AccountKind.addableKinds where !kind.legacyIsMachineBound {
            XCTAssertTrue(AccountRemoval.canRemove(kind.rawValue), kind.rawValue)
        }
    }
}

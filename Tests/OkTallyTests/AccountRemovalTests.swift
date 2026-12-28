import XCTest
@testable import OkTally

final class AccountRemovalTests: XCTestCase {

    func test_everyAccountCanLeave() {
        for kind in AccountKind.allCases where kind != .grokbot { XCTAssertTrue(AccountRemoval.canRemove(kind.rawValue), kind.rawValue) }
        XCTAssertTrue(AccountRemoval.canRemove("cursor#abc123"))
        XCTAssertFalse(AccountRemoval.canRemove("cursor-grokbot"), "sai junto com o Cursor dele")
        XCTAssertFalse(AccountRemoval.canRemove("cursor-grokbot#abc123"))
        XCTAssertFalse(AccountRemoval.canRemove("ghost"))
    }
}

import XCTest
@testable import OkTally

final class AccountDirectoryTests: XCTestCase {
    private let twoClaudes = AccountDirectory(accounts: [AccountInstance(id: "claude", kind: .claude),
                                                         AccountInstance(id: "claude#abc123", kind: .claude)])

    /// A posição entre as irmãs é o que dá a cada uma um tom diferente.
    func test_ordinal_countsAmongAccountsOfTheSameKind() {
        XCTAssertEqual(twoClaudes.ordinal(of: "claude"), 1)
        XCTAssertEqual(twoClaudes.ordinal(of: "claude#abc123"), 2)
        XCTAssertNil(twoClaudes.ordinal(of: "codex"))
    }

    func test_ordinal_grokBotFollowsItsCursor() {
        let dir = AccountDirectory(accounts: [AccountInstance(id: "cursor", kind: .cursor),
                                              AccountInstance(id: "cursor#abc123", kind: .cursor)])
        XCTAssertEqual(dir.ordinal(of: "cursor-grokbot"), 1)
        XCTAssertEqual(dir.ordinal(of: "cursor-grokbot#abc123"), 2)
    }

    func test_name_saysTheProviderAndWhatSetsTheAccountApart() {
        let dir = AccountDirectory(accounts: [
            AccountInstance(id: "claude", kind: .claude), AccountInstance(id: "kiro", kind: .kiro, nickname: "Lab"),
            AccountInstance(id: "codex", kind: .codex, email: "time@exemplo.com"), AccountInstance(id: "codex#abc123", kind: .codex, nickname: "Trabalho")
        ])
        XCTAssertEqual(dir.name(for: "claude", fallback: "?"), "Claude")
        XCTAssertEqual(dir.name(for: "kiro", fallback: "?"), "Kiro Lab")
        XCTAssertEqual(dir.name(for: "codex", fallback: "?"), "Codex time")
        XCTAssertEqual(dir.name(for: "codex#abc123", fallback: "?"), "Codex Trabalho")
        XCTAssertEqual(dir.name(for: "novo", fallback: "Novo"), "Novo")
    }
}

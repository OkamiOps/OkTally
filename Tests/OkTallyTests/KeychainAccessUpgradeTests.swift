// Tests/OkTallyTests/KeychainAccessUpgradeTests.swift
import XCTest
@testable import OkTally

/// Um Keychain em memória que respeita dono, como o de verdade: cada item só abre para a
/// assinatura que ele conhece, e gravar de novo troca o dono.
private final class FakeVault: SecretVault {
    enum Owner { case certificate, team, stranger }
    struct Item: Equatable { var data: Data; var owner: Owner }

    var items: [String: Item] = [:]
    /// Serviços em que gravar falha (Keychain trancado, disco cheio, app morto no meio).
    var refusesToAdd: (String) -> Bool = { _ in false }
    /// Serviços que o macOS não deixa apagar (no 27, só o app com o nome de quem criou).
    var refusesToRemove: (String) -> Bool = { _ in false }
    var isLocked = false
    private(set) var removals = 0

    init(_ items: [String: (String, Owner)]) {
        self.items = items.mapValues { Item(data: Data($0.0.utf8), owner: $0.1) }
    }

    func services() -> [String] { items.keys.sorted() }
    func read(_ service: String) -> Data? {
        guard !isLocked, let item = items[service], item.owner != .stranger else { return nil }
        return item.data
    }
    func add(_ data: Data, service: String) -> Bool {
        guard items[service] == nil, !refusesToAdd(service) else { return false }
        items[service] = Item(data: data, owner: .team)
        return true
    }
    func remove(_ service: String) -> Bool {
        removals += 1
        return !refusesToRemove(service) && items.removeValue(forKey: service) != nil
    }
}

final class KeychainAccessUpgradeTests: XCTestCase {
    private let suite = "KeychainAccessUpgradeTests"
    private var defaults: UserDefaults!
    private let claude = "com.oktally.app.oauth.claude"
    private let codex = "com.oktally.app.oauth.codex#d11ebc"
    private let teamSigned = #"identifier "com.oktally.app" and anchor apple generic and certificate leaf[subject.OU] = "7U9S5DB9K9""#

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func run(_ vault: FakeVault, signedAs requirement: String? = nil) {
        KeychainAccessUpgrade(vault: vault, defaults: defaults, requirement: requirement ?? teamSigned).run()
    }

    private func item(_ text: String, _ owner: FakeVault.Owner) -> FakeVault.Item {
        .init(data: Data(text.utf8), owner: owner)
    }

    func test_loginsOpenToAnySignatureOfTheTeam_withTheSameSecret() {
        let vault = FakeVault([claude: ("token-a", .certificate), codex: ("token-b", .certificate)])
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-a", .team), codex: item("token-b", .team)])
    }

    func test_itemTheAppCannotOpen_isLeftAsItIs() {
        let vault = FakeVault([claude: ("token-a", .certificate), codex: ("de-outro", .stranger)])
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-a", .team), codex: item("de-outro", .stranger)])
    }

    func test_happensOnlyOnce() {
        let vault = FakeVault([claude: ("token-a", .certificate)])
        run(vault)
        let after = vault.removals
        run(vault)
        XCTAssertEqual(vault.removals, after)
    }

    func test_buildWithoutTheTeamSignature_touchesNothing_andLeavesTheTurnForTheNextOne() {
        let vault = FakeVault([claude: ("token-a", .certificate)])
        run(vault, signedAs: #"cdhash H"eb7bc58a7370cd00f31650012bd1b666dac0d1b0""#)
        XCTAssertEqual(vault.items, [claude: item("token-a", .certificate)])
        XCTAssertEqual(vault.removals, 0)
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-a", .team)])
    }

    func test_whenTheSafetyCopyCannotBeSaved_theOriginalStays_andTheNextLaunchTriesAgain() {
        let vault = FakeVault([claude: ("token-a", .certificate)])
        vault.refusesToAdd = { _ in true }
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-a", .certificate)])
        vault.refusesToAdd = { _ in false }
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-a", .team)])
    }

    func test_whenTheOriginalCannotBeDeleted_nothingChanges_andNoCopyIsLeftBehind() {
        let vault = FakeVault([claude: ("token-a", .certificate), codex: ("token-b", .certificate)])
        vault.refusesToRemove = { $0 == self.claude }
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-a", .certificate), codex: item("token-b", .team)])
    }

    func test_lockedKeychain_isNotTakenForDone() {
        let vault = FakeVault([claude: ("token-a", .certificate)])
        vault.isLocked = true
        run(vault)
        vault.isLocked = false
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-a", .team)])
    }

    func test_interruptedInTheMiddle_theLoginComesBackOnTheNextLaunch() {
        let vault = FakeVault([claude: ("token-a", .certificate)])
        // O app morre depois de apagar o original e antes de gravar de novo.
        vault.refusesToAdd = { $0 == self.claude }
        run(vault)
        XCTAssertNil(vault.items[claude])

        vault.refusesToAdd = { _ in false }
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-a", .team)])
    }

    func test_leftoverCopy_neverReplacesANewerLogin() {
        let vault = FakeVault([claude: ("token-novo", .certificate),
                               claude + KeychainAccessUpgrade.copySuffix: ("token-velho", .team)])
        run(vault)
        XCTAssertEqual(vault.items, [claude: item("token-novo", .team)])
    }

    // MARK: - Keychain de verdade

    /// Um item que não confia em app nenhum é o que uma versão com outra assinatura
    /// encontra. Ler não pode abrir a janela de senha: tem que desistir na hora.
    func test_realItemOfAnotherSignature_isRefusedWithoutAskingForAPassword() throws {
        let vault = KeychainVault(prefix: "com.oktally.tests.")
        let locked = "com.oktally.tests.locked", ours = "com.oktally.tests.ours"
        defer { [locked, ours].forEach { _ = vault.remove($0) } }
        [locked, ours].forEach { _ = vault.remove($0) }

        var access: SecAccess?
        XCTAssertEqual(SecAccessCreate("OkTally tests" as CFString, [] as CFArray, &access), errSecSuccess)
        let status = SecItemAdd([
            kSecClass: kSecClassGenericPassword, kSecAttrService: locked, kSecAttrAccount: "oktally",
            kSecValueData: Data("segredo".utf8), kSecAttrAccess: try XCTUnwrap(access)
        ] as CFDictionary, nil)
        try XCTSkipUnless(status == errSecSuccess, "sem Keychain de login nesta máquina (status \(status))")
        XCTAssertTrue(vault.add(Data("nosso".utf8), service: ours))

        let answered = expectation(description: "a leitura voltou sozinha")
        var secrets: [Data?] = []
        DispatchQueue.global().async {
            secrets = [vault.read(locked), vault.read(ours)]
            answered.fulfill()
        }
        wait(for: [answered], timeout: 3)
        XCTAssertEqual(secrets, [nil, Data("nosso".utf8)])
        XCTAssertEqual(Set(vault.services()), [locked, ours], "a lista não depende de abrir os itens")
    }

    // MARK: - Quem este app é para o Keychain

    func test_teamRequirement_isToldApartFromTheOnesTiedToOneCertificate() {
        // Textos copiados de `codesign -d -r-` em builds reais.
        let expected: [String: Bool] = [
            teamSigned: true,
            #"identifier "com.oktally.app" and anchor apple generic and certificate leaf[subject.CN] = "Apple Development: Marcos Santos (36BB73LJ68)" and certificate 1[field.1.2.840.113635.100.6.2.1] /* exists */"#: false,
            #"identifier "com.oktally.app" and anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] /* exists */ and certificate leaf[field.1.2.840.113635.100.6.1.13] /* exists */ and certificate leaf[subject.OU] = "7U9S5DB9K9""#: false,
            #"cdhash H"eb7bc58a7370cd00f31650012bd1b666dac0d1b0""#: false,
            "": false
        ]
        for (requirement, isTeam) in expected {
            XCTAssertEqual(CodeIdentity.opensToWholeTeam(requirement), isTeam, requirement)
        }
    }
}

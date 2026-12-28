import XCTest
@testable import OkTally

@MainActor
final class AgentSkillTests: XCTestCase {
    private var root: URL!
    private var home: URL { root.appending(path: "home") }
    private var app: URL { root.appending(path: "OkTally.app") }
    private let defaults = UserDefaults.forTest()

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try write("#!/bin/sh\n", app.appending(path: "Contents/Helpers/oktally"))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: app.appending(path: "Contents/Helpers/oktally").path)
        try write("não mexa", home.appending(path: ".claude/CLAUDE.md"))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    private func write(_ text: String, _ file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    private func read(_ path: String) -> String? { try? String(contentsOf: home.appending(path: path), encoding: .utf8) }
    private func skill() throws -> AgentSkill { try XCTUnwrap(AgentSkill(app: app, home: home, defaults: defaults)) }

    private let claude = ".claude/skills/oktally/SKILL.md", codex = ".agents/skills/oktally/SKILL.md"

    func test_itExistsOnlyWhereTheCommandDoes() {
        XCTAssertNil(AgentSkill(app: root.appending(path: "Outro.app"), home: home, defaults: defaults))
    }

    func test_turningOn_writesOneFolder_forEachAgentOnThisMac() throws {
        let skill = try skill()
        XCTAssertNil(read(claude), "nasce desligada")

        skill.set(true)

        let text = try XCTUnwrap(read(claude))
        XCTAssertTrue(text.hasPrefix("---\nname: oktally\ndescription: "), "o cabeçalho tem de ser a primeira linha")
        XCTAssertTrue(text.contains(app.path + "/Contents/Helpers/oktally"))
        XCTAssertNil(read(codex), "sem o Codex neste Mac")
        XCTAssertEqual(read(".claude/CLAUDE.md"), "não mexa")
        XCTAssertNil(skill.failure)

        try write("", home.appending(path: ".codex/config.toml"))
        try self.skill().refresh()
        XCTAssertEqual(read(codex), text, "o Codex chegou depois, e a próxima abertura o ensina")
    }

    func test_turningOff_removesOnlyWhatIsOurs() throws {
        let skill = try skill()
        skill.set(true)
        try write("minhas notas", home.appending(path: ".claude/skills/oktally/notas.md"))
        try write("outra", home.appending(path: ".claude/skills/outra/SKILL.md"))

        skill.set(false)

        XCTAssertNil(read(claude))
        XCTAssertEqual(read(".claude/skills/oktally/notas.md"), "minhas notas")
        XCTAssertEqual(read(".claude/skills/outra/SKILL.md"), "outra")

        try FileManager.default.removeItem(at: home.appending(path: ".claude/skills/oktally/notas.md"))
        skill.set(true)
        skill.set(false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appending(path: ".claude/skills/oktally").path))
    }

    func test_someoneElsesSkill_isNeverTouched() throws {
        try write("feita por outra pessoa", home.appending(path: claude))
        let skill = try skill()
        skill.set(true)
        XCTAssertEqual(read(claude), "feita por outra pessoa")
        XCTAssertNotNil(skill.failure)
        skill.set(false)
        XCTAssertEqual(read(claude), "feita por outra pessoa")
        XCTAssertNil(skill.failure)
    }

    /// Depois de uma atualização, ou de mudar o app de pasta, o caminho antigo não pode ficar.
    func test_launching_rewritesAnOldText() throws {
        try skill().set(true)
        try write("velho \(AgentSkill.mark)", home.appending(path: claude))
        try skill().refresh()
        XCTAssertTrue(read(claude)?.contains(app.path) == true)
    }

    func test_aPathWithSpaces_isQuoted() {
        let text = AgentSkill.text(command: "/Volumes/Meu Disco/OkTally.app/Contents/Helpers/oktally")
        XCTAssertTrue(text.contains("Bash(\"/Volumes/Meu Disco/OkTally.app/Contents/Helpers/oktally\" *)"))
        XCTAssertTrue(AgentSkill.text(command: "/Applications/OkTally.app/Contents/Helpers/oktally").contains("\n    /Applications/OkTally.app/Contents/Helpers/oktally\n"))
    }
}

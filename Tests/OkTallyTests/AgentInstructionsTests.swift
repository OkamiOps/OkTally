import XCTest
@testable import OkTally

final class AgentInstructionsTests: XCTestCase {
    func test_instructions_carryACommandThatRunsAsPasted() {
        XCTAssertTrue(AgentInstructions.text(app: URL(filePath: "/Applications/OkTally.app"))
            .contains("`/Applications/OkTally.app/Contents/Helpers/oktally`"))
        XCTAssertTrue(AgentInstructions.text(app: URL(filePath: "/Volumes/Meu Disco/OkTally.app"))
            .contains("`'/Volumes/Meu Disco/OkTally.app/Contents/Helpers/oktally'`"))
    }

    func test_command_onlyExistsInsideABuiltApp() throws {
        let app = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/OkTally.app")
        XCTAssertFalse(AgentInstructions.isAvailable(in: app))

        let helper = app.appending(path: "Contents/Helpers/oktally")
        try FileManager.default.createDirectory(at: helper.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)

        XCTAssertTrue(AgentInstructions.isAvailable(in: app))
    }
}

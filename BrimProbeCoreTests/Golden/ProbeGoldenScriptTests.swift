import XCTest

final class ProbeGoldenScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["UDID"], ["--stall", "UDID", "multi-turn"], ["--stall", "soon", "UDID", "multi-turn"], ["--quick", "UDID", "multi-turn"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Runs one BrimDemo scenario"), "\(arguments): \(result.errors)")
        }
    }

    func test_script_refusesAnUnknownSimulator() throws {
        let result = try runScript(["--record", "--stall", "200", "--capture-text", "00000000-0000-0000-0000-000000000000", "multi-turn"])

        XCTAssertEqual(result.status, 1)
        XCTAssertEqual(result.errors, "error: no iOS simulator 00000000-0000-0000-0000-000000000000\n")
    }

    // MARK: - Helpers

    private func runScript(_ arguments: [String]) throws -> (status: Int32, errors: String) {
        let process = Process()
        let errors = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [RepositoryFiles.url("scripts/probe-golden.sh").path] + arguments
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }
}

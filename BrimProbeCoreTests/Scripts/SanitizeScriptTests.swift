import XCTest

final class SanitizeScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["UDID"], ["--quick", "multi-turn"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(
                result.errors.hasPrefix("Runs one BrimDemo scenario with the probe under Thread Sanitizer"), "\(arguments): \(result.errors)")
        }
    }

    // MARK: - Helpers

    private func runScript(_ arguments: [String]) throws -> (status: Int32, errors: String) {
        try runRepositoryScript("scripts/sanitize-with-probe.sh", arguments)
    }
}

import XCTest

final class ProbeSmokeScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["UDID", "extra"], ["--quick"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Launches BrimDemo with the probe on a simulator"), "\(arguments): \(result.errors)")
        }
    }

    func test_script_refusesAnUnknownSimulator() throws {
        let result = try runScript(["00000000-0000-0000-0000-000000000000"])

        XCTAssertEqual(result.status, 1)
        // Before it, xcrun can warn about the simctl it finds, as on GitHub's machines.
        XCTAssertEqual(result.errors.split(separator: "\n").last, "error: no iOS simulator 00000000-0000-0000-0000-000000000000")
    }

    // MARK: - Helpers

    private func runScript(_ arguments: [String]) throws -> (status: Int32, errors: String) {
        try runRepositoryScript("scripts/probe-smoke.sh", arguments)
    }
}

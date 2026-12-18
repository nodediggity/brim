import XCTest

final class ProbeGoldenScriptTests: XCTestCase {
    func test_script_refusesAnUnknownSimulator() throws {
        let result = try runScript(["--record", "--stall", "200", "--capture-text", "00000000-0000-0000-0000-000000000000", "multi-turn"])

        XCTAssertEqual(result.status, 1)
        // Before it, xcrun can warn about the simctl it finds, as on GitHub's machines.
        XCTAssertEqual(result.errors.split(separator: "\n").last, "error: no iOS simulator 00000000-0000-0000-0000-000000000000")
    }

    // MARK: - Helpers

    private func runScript(_ arguments: [String]) throws -> (status: Int32, errors: String) {
        try runRepositoryScript("scripts/probe-golden.sh", arguments)
    }
}

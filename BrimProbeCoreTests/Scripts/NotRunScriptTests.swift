import XCTest

final class NotRunScriptTests: XCTestCase {
    func test_script_addsTheReasonToTheRunsSummary() throws {
        let summary = FileManager.default.temporaryDirectory.appendingPathComponent("summary-\(UUID().uuidString).md")
        try "Before\n".write(to: summary, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: summary) }

        let result = try runRepositoryScript(
            "scripts/not-run.sh", ["View snapshots", "the main display is 1×"], environment: ["GITHUB_STEP_SUMMARY": summary.path]
        )

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(try String(contentsOf: summary, encoding: .utf8), "Before\n### View snapshots\n\nNot run: the main display is 1×.\n")
    }
}

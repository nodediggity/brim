import XCTest

final class NightlyReportScriptTests: XCTestCase {
    private let run = "https://github.com/nodediggity/brim/actions/runs/1"

    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["success"], ["success", run, "extra"]] {
            let result = try runScript(arguments, openIssue: "")

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Reports the nightly's result in one issue"), "\(arguments): \(result.errors)")
        }
    }

    func test_aFailure_opensAnIssueWhenNoneIsOpen() throws {
        let result = try runScript(["success failure", run], openIssue: "")

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(result.calls.last, "issue create --title The nightly build failed --label nightly --body The nightly build failed: \(run)")
        XCTAssertTrue(result.calls.contains { $0.hasPrefix("label create nightly") }, "\(result.calls)")
    }

    func test_aFailure_commentsOnTheOpenIssue() throws {
        let result = try runScript(["cancelled success", run], openIssue: "12")

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(result.calls.last, "issue comment 12 --body It failed again: \(run)")
    }

    func test_aPass_closesTheOpenIssue() throws {
        let result = try runScript(["success success", run], openIssue: "12")

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(result.calls.last, "issue close 12 --comment It passed again: \(run)")
    }

    func test_aPass_changesNothingWhenNoIssueIsOpen() throws {
        let result = try runScript(["success success", run], openIssue: "")

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(result.calls.filter { !$0.hasPrefix("issue list") }, [])
    }

    func test_noResults_countAsAFailure() throws {
        let result = try runScript(["", run], openIssue: "12")

        XCTAssertEqual(result.calls.last, "issue comment 12 --body It failed again: \(run)")
    }

    // MARK: - Helpers

    /// Runs the script with a `gh` that records its arguments, one call a line, and lists `openIssue` as open.
    private func runScript(_ arguments: [String], openIssue: String) throws -> (status: Int32, errors: String, calls: [String]) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gh-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let calls = folder.appendingPathComponent("calls")
        let gh = folder.appendingPathComponent("gh")
        try """
        #!/bin/bash
        echo "$*" >> "\(calls.path)"
        [[ "$1 $2" == "issue list" ]] && echo "\(openIssue)"
        exit 0
        """.write(to: gh, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: gh.path)

        let path = "\(folder.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
        let result = try runRepositoryScript("scripts/report-nightly.sh", arguments, environment: ["PATH": path])
        let recorded = (try? String(contentsOf: calls, encoding: .utf8)) ?? ""
        return (result.status, result.errors, recorded.split(separator: "\n").map(String.init))
    }
}

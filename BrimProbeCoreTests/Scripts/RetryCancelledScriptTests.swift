import XCTest

final class RetryCancelledScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["42", "43"]] {
            let result = try runScript(arguments, jobs: [])

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Reruns a run's failed jobs"), "\(arguments): \(result.errors)")
            XCTAssertFalse(result.reran)
        }
    }

    func test_script_rerunsARunWhoseOnlyFailuresAreJobsNoRunnerTook_namingThem() throws {
        let result = try runScript(
            ["42"],
            jobs: [
                .init(name: "Format", conclusion: "success"),
                .init(name: "Docs", conclusion: "cancelled", annotation: notAcquired),
                .init(name: "Probe on iOS 27.2", conclusion: "cancelled", annotation: notAcquired),
                .init(name: "test", conclusion: "failure"),
                .init(name: "Pages", conclusion: "skipped"),
            ])

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertTrue(result.reran)
        XCTAssertTrue(result.errors.contains("Docs, Probe on iOS 27.2"), result.errors)
    }

    func test_script_countsTheNightlysGateAsTheGate() throws {
        let result = try runScript(
            ["42"],
            jobs: [
                .init(name: "CI on xcode-27 / Docs", conclusion: "cancelled", annotation: notAcquired),
                .init(name: "CI on xcode-27 / test", conclusion: "failure"),
            ])

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertTrue(result.reran)
    }

    func test_script_leavesARunWithARealFailure() throws {
        let result = try runScript(
            ["42"],
            jobs: [
                .init(name: "Docs", conclusion: "cancelled", annotation: notAcquired),
                .init(name: "Build and test (default)", conclusion: "failure"),
                .init(name: "test", conclusion: "failure"),
            ])

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertFalse(result.reran)
        XCTAssertTrue(result.errors.contains("Build and test (default)"), result.errors)
    }

    func test_script_leavesAJobCancelledForAnotherReason() throws {
        let result = try runScript(
            ["42"],
            jobs: [
                .init(name: "Docs", conclusion: "cancelled", annotation: "The operation was canceled."),
                .init(name: "test", conclusion: "failure"),
            ])

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertFalse(result.reran)
        XCTAssertTrue(result.errors.contains("Docs"), result.errors)
    }

    func test_script_stopsAfterTheThirdAttempt() throws {
        let jobs: [Job] = [.init(name: "Docs", conclusion: "cancelled", annotation: notAcquired), .init(name: "test", conclusion: "failure")]

        XCTAssertTrue(try runScript(["42"], attempt: 2, jobs: jobs).reran)

        let third = try runScript(["42"], attempt: 3, jobs: jobs)

        XCTAssertEqual(third.status, 0, third.errors)
        XCTAssertFalse(third.reran)
        XCTAssertTrue(third.errors.contains("attempt 3"), third.errors)
    }

    // MARK: - Helpers

    private let notAcquired = "The job was not acquired by Runner of type hosted even after multiple attempts"

    private struct Job {
        let name: String
        let conclusion: String
        var annotation: String?
    }

    /// Runs the script with a `gh` that serves run 42 at `attempt` with `jobs`, and records a rerun.
    private func runScript(_ arguments: [String], attempt: Int = 1, jobs: [Job]) throws -> (status: Int32, errors: String, reran: Bool) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("retry-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }

        func json(_ object: Any) throws -> Data { try JSONSerialization.data(withJSONObject: object) }
        try json(["run_attempt": attempt]).write(to: folder.appendingPathComponent("run.json"))
        let entries = jobs.enumerated().map {
            ["id": 100 + $0.offset, "name": $0.element.name, "conclusion": $0.element.conclusion] as [String: Any]
        }
        try json(["total_count": jobs.count, "jobs": entries]).write(to: folder.appendingPathComponent("jobs-\(attempt).json"))
        for (offset, job) in jobs.enumerated() {
            let annotations = job.annotation.map { [["message": $0]] } ?? []
            try json(annotations).write(to: folder.appendingPathComponent("annotations-\(100 + offset).json"))
        }

        let gh = folder.appendingPathComponent("gh")
        try """
        #!/bin/bash
        if [[ "$1 $2 $3 $4" == "run rerun 42 --failed" ]]; then touch "\(folder.path)/reran"; exit 0; fi
        path=${*: -1}
        case "$path" in
          repos/owner/brim/actions/runs/42) cat "\(folder.path)/run.json" ;;
          repos/owner/brim/actions/runs/42/attempts/*/jobs) attempt=${path%/jobs}; cat "\(folder.path)/jobs-${attempt##*/}.json" ;;
          repos/owner/brim/check-runs/*/annotations) id=${path%/annotations}; cat "\(folder.path)/annotations-${id##*/}.json" ;;
          *) echo "unexpected: $*" >&2; exit 1 ;;
        esac
        """.write(to: gh, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: gh.path)

        let path = "\(folder.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
        let result = try runRepositoryScript("scripts/retry-cancelled.sh", arguments, environment: ["PATH": path, "GH_REPO": "owner/brim"])
        return (result.status, result.errors, FileManager.default.fileExists(atPath: folder.appendingPathComponent("reran").path))
    }
}

import XCTest

final class FormatScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [["--fix"], ["--check", "extra"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Formats Brim's Swift files"), "\(arguments): \(result.errors)")
            XCTAssertEqual(result.calls, [], "\(arguments)")
        }
    }

    func test_script_formatsEveryTrackedSwiftFileInPlace_withTheRepositorysConfiguration() throws {
        let result = try runScript([])

        XCTAssertEqual(result.status, 0, result.errors)
        let call = try XCTUnwrap(result.calls.first)
        XCTAssertEqual(Array(call.prefix(6)), ["swift-format", "format", "--in-place", "--parallel", "--configuration", ".swift-format"])
        XCTAssertTrue(call.contains("BrimCore/Session Insights/SessionInsights.swift"), "a path with a space is one argument")
        XCTAssertTrue(call.contains("BrimProbeCoreTests/Scripts/FormatScriptTests.swift"))
        XCTAssertTrue(call.dropFirst(6).allSatisfy { $0.hasSuffix(".swift") && !$0.hasPrefix(".build/") })
    }

    func test_check_lintsStrictly_failingWhenTheFormatterFindsAProblem() throws {
        let passing = try runScript(["--check"])

        XCTAssertEqual(passing.status, 0, passing.errors)
        XCTAssertEqual(
            Array(try XCTUnwrap(passing.calls.first).prefix(6)),
            ["swift-format", "lint", "--strict", "--parallel", "--configuration", ".swift-format"])

        let failing = try runScript(["--check"], status: 1)

        XCTAssertEqual(failing.status, 1)
        XCTAssertTrue(failing.errors.contains("scripts/format.sh"), "says how to fix it: \(failing.errors)")
    }

    // MARK: - Helpers

    /// Runs the script with an `xcrun` that records each call's arguments, one to a line, and exits with `status`.
    private func runScript(_ arguments: [String], status: Int32 = 0) throws -> (status: Int32, errors: String, calls: [[String]]) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("format-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let calls = folder.appendingPathComponent("calls")
        let xcrun = folder.appendingPathComponent("xcrun")
        try """
        #!/bin/bash
        printf '%s\\n' "$@" >> "\(calls.path)"
        echo "--end--" >> "\(calls.path)"
        exit \(status)
        """.write(to: xcrun, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: xcrun.path)

        let path = "\(folder.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
        let result = try runRepositoryScript("scripts/format.sh", arguments, environment: ["PATH": path])
        let recorded = (try? String(contentsOf: calls, encoding: .utf8)) ?? ""
        let split = recorded.components(separatedBy: "--end--\n").filter { !$0.isEmpty }.map { $0.split(separator: "\n").map(String.init) }
        return (result.status, result.errors, split)
    }
}

import XCTest
import BrimCore

final class ProcessRunnerTerminationTests: XCTestCase {
    func test_terminateAll_sendsEveryRunningChildSIGTERM() async throws {
        let directory = try makeTemporaryDirectory()
        let runner = ProcessRunner()
        let streamed = try await startStreaming(runner, pidFile: directory.appendingPathComponent("stream").path)
        let outputPid = directory.appendingPathComponent("output").path
        let output = Task {
            try await runner.output("/bin/sh", ["-c", "echo $$ > '\(outputPid)'; exec sleep 5"], timeout: .seconds(10))
        }
        try await waitForFile(outputPid)

        runner.terminateAll()

        try await assertEnds(pidIn: directory.appendingPathComponent("stream").path)
        try await assertEnds(pidIn: outputPid)
        await assertEndedBySIGTERM { _ = try await streamed.value }
        await assertEndedBySIGTERM { _ = try await output.value }
    }

    func test_terminateAll_leavesAnotherRunnersChildrenAlone() async throws {
        let directory = try makeTemporaryDirectory()
        let runner = ProcessRunner()
        let other = ProcessRunner()
        let pidFile = directory.appendingPathComponent("other").path
        let streamed = try await startStreaming(other, pidFile: pidFile)

        runner.terminateAll()
        try await Task.sleep(for: .milliseconds(200))

        let pid = try XCTUnwrap(pid_t(String(contentsOfFile: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        XCTAssertEqual(kill(pid, 0), 0, "another runner's child was ended")
        other.terminateAll()
        await assertEndedBySIGTERM { _ = try await streamed.value }
    }

    func test_runningCount_countsChildrenUntilTheyExit() async throws {
        let directory = try makeTemporaryDirectory()
        let runner = ProcessRunner()
        XCTAssertEqual(runner.runningCount, 0)

        let long = try await startStreaming(runner, pidFile: directory.appendingPathComponent("long").path)
        let short = Task { try await runner.output("/bin/sh", ["-c", "sleep 0.3"], timeout: .seconds(10)) }
        try await waitUntil { runner.runningCount == 2 }

        _ = try await short.value
        try await waitUntil { runner.runningCount == 1 }

        runner.terminateAll()
        await assertEndedBySIGTERM { _ = try await long.value }
        try await waitUntil { runner.runningCount == 0 }
    }

    func test_runningCount_doesNotCountAChildThatFailedToLaunch() async {
        let runner = ProcessRunner()

        _ = try? await runner.output("/nonexistent/tool", [], timeout: .seconds(5))
        do {
            for try await _ in runner.lines("/nonexistent/tool", []) {}
        } catch {}

        XCTAssertEqual(runner.runningCount, 0)
    }

    func test_terminateAll_doesNothingWithoutRunningChildren() async throws {
        let runner = ProcessRunner()
        runner.terminateAll()

        _ = try await runner.output("/bin/sh", ["-c", "true"], timeout: .seconds(5))
        runner.terminateAll()

        XCTAssertEqual(runner.runningCount, 0)
    }

    // MARK: - Helpers

    /// Starts a streamed child that writes its pid and then waits, consumed by the returned task.
    private func startStreaming(_ runner: ProcessRunner, pidFile: String) async throws -> Task<[String], any Error> {
        let stream = runner.lines("/bin/sh", ["-c", "echo $$ > '\(pidFile)'; exec sleep 5"])
        let task = Task {
            var lines: [String] = []
            for try await line in stream {
                lines.append(line)
            }
            return lines
        }
        try await waitForFile(pidFile)
        return task
    }

    private func assertEndedBySIGTERM(
        _ operation: () async throws -> Void, file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            try await operation()
            XCTFail("Expected an error", file: file, line: line)
        } catch {
            let exit = error as? ProcessRunner.NonZeroExit
            XCTAssertEqual(exit?.status, 15, "\(error)", file: file, line: line)
            XCTAssertEqual(exit?.endedBySignal, true, "\(error)", file: file, line: line)
        }
    }

    private func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<200 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition(), "condition not met within two seconds", file: file, line: line)
    }
}

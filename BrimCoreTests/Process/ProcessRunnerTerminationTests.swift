import XCTest
import BrimCore

final class ProcessRunnerTerminationTests: XCTestCase {
    func test_terminateAll_sendsEveryRunningChildSIGTERM() async throws {
        let directory = try makeTemporaryDirectory()
        let runner = ProcessRunner()
        let streamed = try await startStreaming(runner, pidFile: directory.appendingPathComponent("stream").path)
        let outputPid = directory.appendingPathComponent("output").path
        let output = Task {
            try await runner.output("/bin/sh", ["-c", pidWritingScript(outputPid)], timeout: .seconds(10))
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
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(kill(try pid(in: pidFile), 0), 0, "another runner's child was ended")
        other.terminateAll()
        await assertEndedBySIGTERM { _ = try await streamed.value }
    }

    func test_runningCount_countsChildrenUntilTheyExit() async throws {
        let directory = try makeTemporaryDirectory()
        let runner = ProcessRunner()
        XCTAssertEqual(runner.runningCount, 0)

        let long = try await startStreaming(runner, pidFile: directory.appendingPathComponent("long").path)
        let short = Task { try await runner.output("/bin/sh", ["-c", "sleep 0.3"], timeout: .seconds(10)) }
        await assertEventually { runner.runningCount == 2 }

        _ = try await short.value
        await assertEventually { runner.runningCount == 1 }

        runner.terminateAll()
        await assertEndedBySIGTERM { _ = try await long.value }
        await assertEventually { runner.runningCount == 0 }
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
        let stream = runner.lines("/bin/sh", ["-c", pidWritingScript(pidFile)])
        let task = Task { try await collectLines(stream) }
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

    private func assertEventually(_ condition: @Sendable () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        let met = await eventually(timeout: .seconds(2), condition)
        XCTAssertTrue(met, "condition not met within two seconds", file: file, line: line)
    }
}

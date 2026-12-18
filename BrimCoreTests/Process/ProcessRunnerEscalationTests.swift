import BrimCore
import XCTest

final class ProcessRunnerEscalationTests: XCTestCase {
    func test_lines_killsAChildIgnoringSIGTERMOnceTheGracePeriodPasses() async throws {
        let pidFile = try makeTemporaryDirectory().appendingPathComponent("pid").path
        let runner = ProcessRunner(gracePeriod: .milliseconds(300))

        for try await _ in runner.lines("/bin/sh", ["-c", ignoringSIGTERM(pidWritingScript(pidFile, then: "echo ready; exec sleep 30"))]) {
            break
        }

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(kill(try pid(in: pidFile), 0), 0, "Expected the child still running within the grace period")
        try await assertEnds(pidIn: pidFile)
    }

    func test_output_killsAChildIgnoringSIGTERMAfterTheTimeout() async throws {
        let pidFile = try makeTemporaryDirectory().appendingPathComponent("pid").path
        let runner = ProcessRunner(gracePeriod: .milliseconds(100))

        _ = try? await runner.output(
            "/bin/sh", ["-c", ignoringSIGTERM(pidWritingScript(pidFile, then: "exec sleep 30"))], timeout: .milliseconds(300))

        try await assertEnds(pidIn: pidFile)
    }

    func test_terminateAll_killsAChildIgnoringSIGTERMBeforeReturning() async throws {
        let pidFile = try makeTemporaryDirectory().appendingPathComponent("pid").path
        let runner = ProcessRunner(gracePeriod: .milliseconds(200))
        let stream = runner.lines("/bin/sh", ["-c", ignoringSIGTERM(pidWritingScript(pidFile, then: "exec sleep 30"))])
        let consumer = Task { try await collectLines(stream) }
        try await waitForFile(pidFile)
        let start = ContinuousClock.now

        runner.terminateAll()

        XCTAssertGreaterThanOrEqual(ContinuousClock.now - start, .milliseconds(200))
        try await assertEnds(pidIn: pidFile)
        _ = try? await consumer.value
    }

    func test_terminateAll_returnsOnceEveryChildHasEnded() async throws {
        let pidFile = try makeTemporaryDirectory().appendingPathComponent("pid").path
        let runner = ProcessRunner(gracePeriod: .seconds(5))
        let stream = runner.lines("/bin/sh", ["-c", pidWritingScript(pidFile)])
        let consumer = Task { try await collectLines(stream) }
        try await waitForFile(pidFile)
        let start = ContinuousClock.now

        runner.terminateAll()

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
        try await assertEnds(pidIn: pidFile)
        _ = try? await consumer.value
    }

    // MARK: - Helpers

    /// Sets the trap first, so a test that signals the child once it has written its pid can't reach it before the trap.
    private func ignoringSIGTERM(_ command: String) -> String {
        "trap '' TERM; \(command)"
    }
}

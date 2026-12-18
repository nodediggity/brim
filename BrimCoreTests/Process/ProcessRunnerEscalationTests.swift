import BrimCore
import XCTest

final class ProcessRunnerEscalationTests: XCTestCase {
    func test_lines_killsAChildIgnoringSIGTERMOnceTheGracePeriodPasses() async throws {
        let runner = ProcessRunner(gracePeriod: .milliseconds(300))
        let start = ContinuousClock.now

        let pid = try await firstLinePid(of: runner.lines("/bin/sh", ["-c", ignoringSIGTERM("echo $$; exec sleep 30")]))

        await assertEnds(pid)
        XCTAssertGreaterThanOrEqual(ContinuousClock.now - start, .milliseconds(300), "Expected the child to outlive SIGTERM")
    }

    func test_output_killsAChildIgnoringSIGTERMAfterTheTimeout() async throws {
        let pipe = try NamedPipe(in: makeTemporaryDirectory())
        let runner = ProcessRunner(gracePeriod: .milliseconds(100))
        let start = ContinuousClock.now
        let script = ignoringSIGTERM("echo $$ > '\(pipe.path)'; exec sleep 30")

        async let output = try? runner.output("/bin/sh", ["-c", script], timeout: .milliseconds(300))
        let pid = try await pipe.readPid()
        _ = await output

        await assertEnds(pid)
        XCTAssertGreaterThanOrEqual(ContinuousClock.now - start, .milliseconds(400), "Expected the child to outlive SIGTERM")
    }

    func test_terminateAll_killsAChildIgnoringSIGTERMBeforeReturning() async throws {
        let runner = ProcessRunner(gracePeriod: .milliseconds(200))
        var lines = runner.lines("/bin/sh", ["-c", ignoringSIGTERM("echo $$; exec sleep 30")]).makeAsyncIterator()
        let pid = try await nextLinePid(&lines)
        let start = ContinuousClock.now

        runner.terminateAll()

        XCTAssertGreaterThanOrEqual(ContinuousClock.now - start, .milliseconds(200))
        await assertEnds(pid)
    }

    func test_terminateAll_returnsOnceEveryChildHasEnded() async throws {
        let runner = ProcessRunner(gracePeriod: .seconds(5))
        var lines = runner.lines("/bin/sh", ["-c", "echo $$; exec sleep 5"]).makeAsyncIterator()
        let pid = try await nextLinePid(&lines)
        let start = ContinuousClock.now

        runner.terminateAll()

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
        XCTAssertNotEqual(kill(pid, 0), 0, "Expected the child ended and reaped")
    }

    // MARK: - Helpers

    /// Sets the trap before `command` runs, so a test that signals the child once it has said it is ready can't reach
    /// it before the trap.
    private func ignoringSIGTERM(_ command: String) -> String {
        "trap '' TERM; \(command)"
    }
}

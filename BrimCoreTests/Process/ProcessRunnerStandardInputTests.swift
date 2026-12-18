import BrimCore
import XCTest

final class ProcessRunnerStandardInputTests: XCTestCase {
    func test_lines_keepsStandardInputOpenWhileTheConsumerReads() async throws {
        let runner = ProcessRunner(gracePeriod: .seconds(5))
        var lines = runner.lines("/bin/sh", ["-c", printStandardInputState]).makeAsyncIterator()

        let state = try await lines.next()

        XCTAssertEqual(state, "open")
    }

    func test_lines_closesStandardInputWhenTheConsumerStops() async throws {
        let marker = try makeTemporaryDirectory().appendingPathComponent("eof").path
        let runner = ProcessRunner(gracePeriod: .seconds(5))
        let start = ContinuousClock.now

        let pid = try await firstLinePid(of: runner.lines("/bin/sh", ["-c", endingAtEndOfInput(marker)]))

        await assertEnds(pid)
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2), "Expected the child to end before the grace period")
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker), "Expected the child to read end of file")
    }

    func test_terminateAll_closesStandardInputBeforeEscalating() async throws {
        let marker = try makeTemporaryDirectory().appendingPathComponent("eof").path
        let runner = ProcessRunner(gracePeriod: .seconds(5))
        var lines = runner.lines("/bin/sh", ["-c", endingAtEndOfInput(marker)]).makeAsyncIterator()
        _ = try await nextLinePid(&lines)
        let start = ContinuousClock.now

        runner.terminateAll()

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker), "Expected the child to read end of file")
    }

    // MARK: - Helpers

    /// Ignores SIGTERM, so only end of file on standard input ends it before SIGKILL. Prints its pid once the trap is
    /// set, and writes `marker` when it reads end of file.
    private func endingAtEndOfInput(_ marker: String) -> String {
        "trap '' TERM; echo $$; read _; echo eof > '\(marker)'"
    }
}

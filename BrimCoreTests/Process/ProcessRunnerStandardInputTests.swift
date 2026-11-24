import XCTest
import BrimCore

final class ProcessRunnerStandardInputTests: XCTestCase {
    func test_lines_closesStandardInputWhenTheConsumerStops() async throws {
        let (pidFile, marker) = try makePaths()
        let runner = ProcessRunner(gracePeriod: .seconds(5))

        for try await _ in runner.lines("/bin/sh", ["-c", pidWritingScript(pidFile, then: endingAtEndOfInput(marker))]) {
            try await assertStandardInputOpen(marker)
            break
        }

        try await waitForFile(marker)
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker), "Expected the child to read end of file")
        try await assertEnds(pidIn: pidFile)
    }

    func test_terminateAll_closesStandardInputBeforeEscalating() async throws {
        let (pidFile, marker) = try makePaths()
        let runner = ProcessRunner(gracePeriod: .seconds(5))
        let stream = runner.lines("/bin/sh", ["-c", pidWritingScript(pidFile, then: endingAtEndOfInput(marker))])
        let consumer = Task { try await collectLines(stream) }
        try await waitForFile(pidFile)
        try await assertStandardInputOpen(marker)
        let start = ContinuousClock.now

        runner.terminateAll()

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker), "Expected the child to read end of file")
        try await assertEnds(pidIn: pidFile)
        _ = try? await consumer.value
    }

    // MARK: - Helpers

    private func makePaths() throws -> (pidFile: String, marker: String) {
        let directory = try makeTemporaryDirectory()
        return (directory.appendingPathComponent("pid").path, directory.appendingPathComponent("eof").path)
    }

    /// Ignores SIGTERM, so only end of file on standard input ends it before SIGKILL; writes `marker` when it reads it.
    private func endingAtEndOfInput(_ marker: String) -> String {
        "trap '' TERM; echo ready; read _; echo eof > '\(marker)'"
    }

    private func assertStandardInputOpen(_ marker: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker), "Expected standard input open while the child runs", file: file, line: line)
    }
}

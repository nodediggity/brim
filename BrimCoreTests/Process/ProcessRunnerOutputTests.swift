import XCTest
import BrimCore

final class ProcessRunnerOutputTests: XCTestCase {
    func test_output_collectsStandardOutput() async throws {
        let output = try await run("printf 'first\\nsecond'")

        XCTAssertEqual(String(decoding: output, as: UTF8.self), "first\nsecond")
    }

    func test_output_collectsLargeOutput() async throws {
        let output = try await run("head -c 3000000 /dev/zero")

        XCTAssertEqual(output.count, 3_000_000)
    }

    func test_output_throwsTheCommandStatusAndStandardErrorOnANonZeroExit() async {
        await assertThrows(
            try await run("printf out; printf 'went wrong\\n' >&2; exit 3"),
            ProcessRunner.NonZeroExit(command: ["/bin/sh", "-c", "printf out; printf 'went wrong\\n' >&2; exit 3"], status: 3, standardError: "went wrong\n"))
    }

    func test_output_keepsTheLast4KiBOfStandardError() async throws {
        do {
            _ = try await run("head -c 10000 /dev/zero | tr '\\0' x >&2; printf END >&2; exit 1")
            XCTFail("Expected an error")
        } catch let error as ProcessRunner.NonZeroExit {
            XCTAssertEqual(error.standardError.utf8.count, 4096)
            XCTAssertTrue(error.standardError.hasSuffix("xxxEND"))
        }
    }

    func test_output_readsLargeStandardErrorWithoutBlockingTheChild() async throws {
        let output = try await run("head -c 1000000 /dev/zero >&2; printf done")

        XCTAssertEqual(String(decoding: output, as: UTF8.self), "done")
    }

    func test_output_reportsTheSignalThatEndedTheProcess() async {
        await assertThrows(
            try await run("kill -TERM $$"),
            ProcessRunner.NonZeroExit(command: ["/bin/sh", "-c", "kill -TERM $$"], status: 15, standardError: ""))
    }

    func test_output_throwsTheSystemErrorWhenTheExecutableCannotBeLaunched() async {
        do {
            _ = try await ProcessRunner().output("/nonexistent/tool", [], timeout: .seconds(5))
            XCTFail("Expected an error")
        } catch {
            XCTAssertFalse(error is ProcessRunner.NonZeroExit)
            XCTAssertFalse(error is ProcessRunner.TimedOut)
        }
    }

    func test_output_mergesTheGivenEnvironmentOverItsOwn() async throws {
        let home = try XCTUnwrap(ProcessInfo.processInfo.environment["HOME"])
        let output = try await run(
            #"printf '%s|%s|%s' "$BRIM_TEST_VALUE" "$HOME" "$USER""#,
            environment: ["BRIM_TEST_VALUE": "given", "USER": "replaced"])

        XCTAssertEqual(String(decoding: output, as: UTF8.self), "given|\(home)|replaced")
    }

    func test_output_endsShortlyAfterExitWhileAGrandchildHoldsThePipes() async throws {
        let start = ContinuousClock.now
        let output = try await run("(sleep 5) & printf done")

        XCTAssertEqual(String(decoding: output, as: UTF8.self), "done")
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
    }

    func test_output_terminatesTheChildAndThrowsWhenTheTimeoutPasses() async throws {
        let pidFile = try makeTemporaryDirectory().appendingPathComponent("pid").path
        let script = "echo $$ > '\(pidFile)'; exec sleep 5"
        let start = ContinuousClock.now

        await assertThrows(
            try await run(script, timeout: .milliseconds(300)),
            ProcessRunner.TimedOut(command: ["/bin/sh", "-c", script], timeout: .milliseconds(300)))

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
        try await assertEnds(pidIn: pidFile)
    }

    func test_output_throwsAtTheTimeoutEvenWhenTheChildIgnoresTermination() async {
        let script = "trap '' TERM; sleep 3"
        let start = ContinuousClock.now

        await assertThrows(
            try await run(script, timeout: .milliseconds(300)),
            ProcessRunner.TimedOut(command: ["/bin/sh", "-c", script], timeout: .milliseconds(300)))

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
    }

    func test_output_terminatesTheChildWhenCancelled() async throws {
        let pidFile = try makeTemporaryDirectory().appendingPathComponent("pid").path
        let runner = ProcessRunner()
        let task = Task {
            try await runner.output("/bin/sh", ["-c", "echo $$ > '\(pidFile)'; exec sleep 5"], timeout: .seconds(10))
        }
        try await waitForFile(pidFile)

        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
        try await assertEnds(pidIn: pidFile)
    }

    // MARK: - Helpers

    private func run(_ script: String, environment: [String: String] = [:], timeout: Duration = .seconds(10)) async throws -> Data {
        try await ProcessRunner().output("/bin/sh", ["-c", script], environment: environment, timeout: timeout)
    }

    private func assertThrows<E: Error & Equatable>(
        _ operation: @autoclosure () async throws -> Data, _ expected: E, file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            _ = try await operation()
            XCTFail("Expected \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? E, expected, "\(error)", file: file, line: line)
        }
    }

    private func waitForFile(_ path: String) async throws {
        for _ in 0..<200 where !FileManager.default.fileExists(atPath: path) {
            try await Task.sleep(for: .milliseconds(10))
        }
        try await Task.sleep(for: .milliseconds(50))
    }

    /// Fails unless the process whose pid the script wrote ends within two seconds.
    private func assertEnds(pidIn path: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        try await waitForFile(path)
        let text = try String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let pid = try XCTUnwrap(pid_t(text), file: file, line: line)
        for _ in 0..<200 where kill(pid, 0) == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotEqual(kill(pid, 0), 0, "process \(pid) still running", file: file, line: line)
    }
}

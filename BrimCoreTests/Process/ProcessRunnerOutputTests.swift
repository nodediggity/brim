import BrimCore
import XCTest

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
            ProcessRunner.NonZeroExit(
                command: ["/bin/sh", "-c", "printf out; printf 'went wrong\\n' >&2; exit 3"], status: 3, endedBySignal: false,
                standardError: "went wrong\n"))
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
            ProcessRunner.NonZeroExit(command: ["/bin/sh", "-c", "kill -TERM $$"], status: 15, endedBySignal: true, standardError: ""))
    }

    func test_output_tellsAnExitStatusOf15FromTheSignal() async {
        await assertThrows(
            try await run("exit 15"),
            ProcessRunner.NonZeroExit(command: ["/bin/sh", "-c", "exit 15"], status: 15, endedBySignal: false, standardError: ""))
    }

    func test_output_doesNotLaunchTheChildWhenAlreadyCancelled() async {
        let runner = ProcessRunner()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await runner.output("/nonexistent/tool", [], timeout: .seconds(10))
        }

        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError, "launched anyway: \(error)")
        }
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

    func test_output_passesOnNoneOfItsOwnSimctlChildVariables() async throws {
        setenv("SIMCTL_CHILD_BRIM_TEST_INHERITED", "inherited", 1)
        defer { unsetenv("SIMCTL_CHILD_BRIM_TEST_INHERITED") }
        let script = #"printf '%s|%s' "${SIMCTL_CHILD_BRIM_TEST_INHERITED-unset}" "${SIMCTL_CHILD_BRIM_TEST_GIVEN-unset}""#

        let withGiven = try await run(script, environment: ["SIMCTL_CHILD_BRIM_TEST_GIVEN": "given"])
        let withNone = try await run(script)

        XCTAssertEqual(String(decoding: withGiven, as: UTF8.self), "unset|given")
        XCTAssertEqual(String(decoding: withNone, as: UTF8.self), "unset|unset")
    }

    func test_output_endsShortlyAfterExitWhileAGrandchildHoldsThePipes() async throws {
        let start = ContinuousClock.now
        let output = try await run("(sleep 5) & printf done")

        XCTAssertEqual(String(decoding: output, as: UTF8.self), "done")
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
    }

    func test_output_terminatesTheChildAndThrowsWhenTheTimeoutPasses() async throws {
        let pipe = try NamedPipe(in: makeTemporaryDirectory())
        let script = "echo $$ > '\(pipe.path)'; exec sleep 5"
        let start = ContinuousClock.now

        async let pid = pipe.readPid()
        await assertThrows(
            try await run(script, timeout: .milliseconds(300)),
            ProcessRunner.TimedOut(command: ["/bin/sh", "-c", script], timeout: .milliseconds(300)))

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
        await assertEnds(try await pid)
    }

    func test_output_throwsAtTheTimeoutEvenWhenTheChildIgnoresTermination() async {
        let script = "trap '' TERM; sleep 3"
        let start = ContinuousClock.now

        await assertThrows(
            try await run(script, timeout: .milliseconds(100)),
            ProcessRunner.TimedOut(command: ["/bin/sh", "-c", script], timeout: .milliseconds(100)))

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
    }

    func test_output_terminatesTheChildWhenCancelled() async throws {
        let pipe = try NamedPipe(in: makeTemporaryDirectory())
        let runner = ProcessRunner()
        let task = Task {
            try await runner.output("/bin/sh", ["-c", "echo $$ > '\(pipe.path)'; exec sleep 5"], timeout: .seconds(10))
        }
        let pid = try await pipe.readPid()

        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
        await assertEnds(pid)
    }

    // MARK: - Helpers

    private func run(_ script: String, environment: [String: String] = [:], timeout: Duration = .seconds(10)) async throws -> Data {
        try await ProcessRunner().output("/bin/sh", ["-c", script], environment: environment, timeout: timeout)
    }
}

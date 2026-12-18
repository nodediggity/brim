import BrimCore
import XCTest

final class ProcessRunnerTerminationTests: XCTestCase {
    func test_terminateAll_sendsEveryRunningChildSIGTERM() async throws {
        let pipe = try NamedPipe(in: makeTemporaryDirectory())
        let runner = ProcessRunner()
        let (streamed, streamedPid) = try await startStreaming(runner)
        let output = Task {
            try await runner.output("/bin/sh", ["-c", "echo $$ > '\(pipe.path)'; exec sleep 5"], timeout: .seconds(10))
        }
        let outputPid = try await pipe.readPid()

        runner.terminateAll()

        await assertEnds(streamedPid)
        await assertEnds(outputPid)
        await assertEndedBySIGTERM { _ = try await streamed.value }
        await assertEndedBySIGTERM { _ = try await output.value }
    }

    func test_terminateAll_leavesAnotherRunnersChildrenAlone() async throws {
        let gate = try NamedPipe(in: makeTemporaryDirectory())
        let runner = ProcessRunner()
        let other = ProcessRunner()
        var lines = other.lines("/bin/sh", ["-c", "echo ready; : < '\(gate.path)'; echo running; exec sleep 5"]).makeAsyncIterator()
        _ = try await lines.next()

        runner.terminateAll()
        await gate.open()

        let line = try await lines.next()
        XCTAssertEqual(line, "running", "another runner's child was ended")
    }

    func test_runningCount_countsChildrenUntilTheyExit() async throws {
        let gate = try NamedPipe(in: makeTemporaryDirectory())
        let runner = ProcessRunner()
        XCTAssertEqual(runner.runningCount, 0)

        let (long, _) = try await startStreaming(runner)
        var short = runner.lines("/bin/sh", ["-c", "echo ready; : < '\(gate.path)'"]).makeAsyncIterator()
        _ = try await short.next()
        XCTAssertEqual(runner.runningCount, 2)

        await gate.open()
        while try await short.next() != nil {}
        XCTAssertEqual(runner.runningCount, 1)

        runner.terminateAll()
        await assertEndedBySIGTERM { _ = try await long.value }
        XCTAssertEqual(runner.runningCount, 0)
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

    /// Starts a streamed child that prints its pid and then waits, consumed by the returned task.
    private func startStreaming(_ runner: ProcessRunner) async throws -> (task: Task<[String], any Error>, pid: pid_t) {
        let stream = runner.lines("/bin/sh", ["-c", "echo $$; exec sleep 5"])
        let (pids, pidArrived) = AsyncStream<pid_t>.makeStream()
        let task = Task {
            var lines: [String] = []
            for try await line in stream {
                if lines.isEmpty, let pid = pid_t(line) { pidArrived.yield(pid) }
                lines.append(line)
            }
            return lines
        }
        var iterator = pids.makeAsyncIterator()
        let first = await iterator.next()
        let pid = try XCTUnwrap(first)
        return (task, pid)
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

}

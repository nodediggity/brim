import BrimCore
import XCTest

final class ProcessRunnerLinesTests: XCTestCase {
    func test_lines_deliversEachLineAsItIsWritten() async throws {
        let start = ContinuousClock.now
        var iterator = ProcessRunner().lines("/bin/sh", ["-c", "echo first; sleep 5; echo second"]).makeAsyncIterator()

        let first = try await iterator.next()

        XCTAssertEqual(first, "first")
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
    }

    func test_lines_splitsOnNewlinesAndRemovesOneCarriageReturn() async throws {
        let received = try await lines(#"printf 'one\r\ntwo\r\r\nthree\n'"#)

        XCTAssertEqual(received, ["one", "two\r", "three"])
    }

    func test_lines_keepsEmptyLines() async throws {
        let received = try await lines(#"printf '\n\nx\n\n'"#)

        XCTAssertEqual(received, ["", "", "x", ""])
    }

    func test_lines_deliversAFinalLineWithoutANewline() async throws {
        let received = try await lines(#"printf 'one\ntwo'"#)

        XCTAssertEqual(received, ["one", "two"])
    }

    func test_lines_givesNothingForNoOutput() async throws {
        let received = try await lines("true")

        XCTAssertEqual(received, [])
    }

    func test_lines_replacesInvalidUTF8() async throws {
        let received = try await lines(#"printf 'a\377b\n'"#)

        XCTAssertEqual(received, ["a\u{FFFD}b"])
    }

    func test_lines_decodesACharacterWrittenInTwoParts() async throws {
        let received = try await lines(#"printf 'caf\303'; sleep 0.05; printf '\251\n'"#)

        XCTAssertEqual(received, ["café"])
    }

    func test_lines_deliversVeryLongLines() async throws {
        let received = try await lines("head -c 200000 /dev/zero | tr '\\0' x; echo; echo end")

        XCTAssertEqual(received.map(\.count), [200_000, 3])
    }

    func test_lines_throwsANonZeroExitAfterTheLines() async {
        var received: [String] = []
        do {
            for try await line in ProcessRunner().lines("/bin/sh", ["-c", "echo one; echo two; echo noise >&2; exit 4"]) {
                received.append(line)
            }
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(
                error as? ProcessRunner.NonZeroExit,
                ProcessRunner.NonZeroExit(
                    command: ["/bin/sh", "-c", "echo one; echo two; echo noise >&2; exit 4"], status: 4, endedBySignal: false, standardError: ""))
        }
        XCTAssertEqual(received, ["one", "two"])
    }

    func test_lines_failsAtOnceWhenTheExecutableCannotBeLaunched() async {
        do {
            for try await _ in ProcessRunner().lines("/nonexistent/tool", []) {}
            XCTFail("Expected an error")
        } catch {
            XCTAssertFalse(error is ProcessRunner.NonZeroExit, "\(error)")
        }
    }

    func test_lines_terminatesTheChildWhenTheConsumerStops() async throws {
        let pid = try await firstLinePid(of: ProcessRunner().lines("/bin/sh", ["-c", "echo $$; exec sleep 5"]))

        await assertEnds(pid)
    }

    func test_lines_terminatesTheChildWithoutAnErrorWhenCancelled() async throws {
        let stream = ProcessRunner().lines("/bin/sh", ["-c", "echo $$; exec sleep 5"])
        let (firstLine, firstLineArrived) = AsyncStream<String>.makeStream()
        let task = Task {
            var lines: [String] = []
            for try await line in stream {
                lines.append(line)
                firstLineArrived.yield(line)
            }
            return lines
        }
        var arrived = firstLine.makeAsyncIterator()
        let first = await arrived.next()
        let pid = try XCTUnwrap(first.flatMap { pid_t($0) })

        task.cancel()

        let received = try await task.value
        XCTAssertEqual(received, ["\(pid)"])
        await assertEnds(pid)
    }

    // MARK: - Helpers

    private func lines(_ script: String) async throws -> [String] {
        try await collectLines(ProcessRunner().lines("/bin/sh", ["-c", script]))
    }
}

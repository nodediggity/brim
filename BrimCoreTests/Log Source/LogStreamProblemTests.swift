import BrimCore
import XCTest

final class LogStreamProblemTests: XCTestCase {
    func test_linesThatAreFine_reportNothing() {
        var sut = Feed()

        XCTAssertFalse(sut.send(instrumentLine("request_start")))
        XCTAssertFalse(sut.send(contextSizeLine("Fetched context size: 4096")))
        XCTAssertFalse(sut.send("not json"))
        XCTAssertNil(sut.problem.current)
    }

    func test_anUnrecognisedLine_isReportedWithTheCountAndTheLastLine() {
        var sut = Feed()

        XCTAssertTrue(sut.send(logLine(message: "odd")))

        XCTAssertEqual(sut.problem.current, .unrecognisedLogLines(count: 1, last: "odd"))
    }

    func test_aLineGivingAnEvent_clearsTheProblemAtOnce() {
        var sut = Feed()
        _ = sut.send(logLine(message: "odd"))

        XCTAssertTrue(sut.send(instrumentLine("request_start")))

        XCTAssertNil(sut.problem.current)
    }

    func test_aClearedProblem_staysClearUntilTheNextUnrecognisedLine() {
        var sut = Feed()
        _ = sut.send(logLine(message: "odd"))
        _ = sut.send(instrumentLine("request_start"))

        XCTAssertFalse(sut.send(instrumentLine("tool_call_start")))
        XCTAssertNil(sut.problem.current)
        XCTAssertTrue(sut.send(logLine(message: "odd again")))
        XCTAssertEqual(sut.problem.current, .unrecognisedLogLines(count: 2, last: "odd again"))
    }

    func test_aGrowingCount_isReportedAtMostOnceAnInterval() {
        var sut = Feed()
        _ = sut.send(logLine(message: "first"))

        XCTAssertFalse(sut.send(logLine(message: "second"), after: LogStreamProblem.countReportInterval - .milliseconds(1)))
        XCTAssertEqual(sut.problem.current, .unrecognisedLogLines(count: 2, last: "second"))
        XCTAssertTrue(sut.send(logLine(message: "third"), after: .milliseconds(1)))
        XCTAssertEqual(sut.problem.current, .unrecognisedLogLines(count: 3, last: "third"))
    }

    func test_modelLinesThatDoNotDecode_setTheFormatNotUnderstoodAtTheThreshold() {
        var sut = Feed()
        let undecodable = logLine(pid: nil)

        for _ in 1..<LogStreamProblem.silentLossAfter {
            XCTAssertFalse(sut.send(undecodable))
        }
        XCTAssertTrue(sut.send(undecodable))

        XCTAssertEqual(sut.problem.current, .logFormatNotUnderstood)
    }

    func test_aModelLineThatDecoded_keepsTheFormatUnderstood() {
        var sut = Feed()
        _ = sut.send(logLine(category: "session", message: "SessionID=S", signpostName: "ToolCalling", signpostType: "begin"))

        for _ in 0..<LogStreamProblem.silentLossAfter {
            XCTAssertFalse(sut.send(logLine(pid: nil)))
        }

        XCTAssertNil(sut.problem.current)
    }

    // MARK: - Helpers

    /// Parses lines and passes each outcome to the problem, on a clock it moves on.
    private struct Feed {
        var parser = makeLogParser()
        var problem = LogStreamProblem()
        var now = ContinuousClock.now

        mutating func send(_ line: String, after elapsed: Duration = .zero) -> Bool {
            now += elapsed
            let events = parser.parse(line: line)
            return problem.update(with: parser.diagnostics, gaveEvents: !events.isEmpty, at: now)
        }
    }
}

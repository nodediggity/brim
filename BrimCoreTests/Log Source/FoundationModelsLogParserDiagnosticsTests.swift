import BrimCore
import XCTest

final class FoundationModelsLogParserDiagnosticsTests: XCTestCase {
    func test_instrumentMessagesOutsideTheFormat_areCountedAsUnrecognised() {
        let malformed = [
            "REQ,E,Q,T,S {\"event\":\"request_start\"}",
            "REQ,E,Q,T::{\"event\":\"request_start\"}",
            "REQ,E,Q,T,S,X::{\"event\":\"request_start\"}",
            "ASK,E,Q,T,S::{\"event\":\"request_start\"}",
            "REQ,E,,T,S::{\"event\":\"request_start\"}",
            "REQ,E,Q,,S::{\"event\":\"request_start\"}",
            "REQ,E,Q,T,::{\"event\":\"request_start\"}",
            "REQ,E,Q,T,S::not json",
            "REQ,E,Q,T,S::[\"request_start\"]",
            "REQ,E,Q,T,S::{\"event\":1}",
            "REQ,E,Q,T,S::{\"data\":{}}",
        ]
        var sut = makeLogParser()

        for message in malformed {
            XCTAssertEqual(sut.parse(line: logLine(message: message)), [], message)
        }

        XCTAssertEqual(sut.diagnostics.unrecognisedLines, malformed.count)
        XCTAssertEqual(sut.diagnostics.lastUnrecognised, malformed.last)
        XCTAssertEqual(sut.diagnostics.linesUsed, 0)
    }

    func test_instrumentMessages_mayLeaveTheEventIDEmptyAndUseEitherPrefix() {
        var sut = makeLogParser()

        XCTAssertEqual(sut.parse(line: logLine(message: "REQ,,Q,T,S::{\"event\":\"request_start\"}")).map(\.payload), [makeRequestStarted("S", "T")])
        XCTAssertEqual(sut.parse(line: logLine(message: "RSP,E,Q,T,S::{\"event\":\"request_start\"}")).map(\.payload), [makeRequestStarted("S", "T")])
        XCTAssertEqual(sut.diagnostics.unrecognisedLines, 0)
    }

    func test_promptCompletionSignpostsWithoutBothIDs_areCountedAsUnrecognised() {
        var sut = makeLogParser()

        _ = sut.parse(line: signpostLine("begin", message: "SessionID=S"))
        _ = sut.parse(line: signpostLine("end", message: "RequestID=R"))

        XCTAssertEqual(sut.diagnostics.unrecognisedLines, 2)
        XCTAssertEqual(sut.diagnostics.lastUnrecognised, "RequestID=R")
    }

    func test_lastUnrecognised_keepsTheFirst200Characters() {
        let message = "REQ" + String(repeating: "x", count: 300)
        var sut = makeLogParser()

        _ = sut.parse(line: logLine(message: message))

        XCTAssertEqual(sut.diagnostics.lastUnrecognised, String(message.prefix(200)))
    }

    func test_linesIgnoredOrWellFormed_areNotUnrecognised() {
        var sut = makeLogParser()

        _ = sut.parse(line: "not json")
        _ = sut.parse(line: logLine(category: "InstrumentSignpost", message: "anything"))
        _ = sut.parse(line: instrumentLine("tool_call_start"))
        _ = sut.parse(line: contextSizeLine("Something else"))
        _ = sut.parse(line: signpostLine("event", message: "SessionID=S RequestID=R"))

        XCTAssertEqual(sut.diagnostics.unrecognisedLines, 0)
        XCTAssertNil(sut.diagnostics.lastUnrecognised)
    }

    func test_modelLinesRead_countsInstrumentAndSessionLinesWhetherOrNotTheyGiveEvents() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start"))
        _ = sut.parse(line: instrumentLine("response_start"))
        _ = sut.parse(line: logLine(message: "no separator"))
        _ = sut.parse(line: signpostLine("begin"))
        _ = sut.parse(line: logLine(category: "session", message: "SessionID=S", signpostName: "ToolCalling", signpostType: "begin"))

        XCTAssertEqual(sut.diagnostics.modelLinesRead, 5)
    }

    func test_modelLinesRead_countsModelLinesThatNoLongerDecode() {
        var sut = makeLogParser()

        _ = sut.parse(line: logLine(pid: nil))
        _ = sut.parse(line: logLine(timestamp: "2026-10-11T17:44:44Z"))
        _ = sut.parse(line: instrumentLine("request_start").replacingOccurrences(of: "\"eventMessage\"", with: "\"composedMessage\""))
        _ = sut.parse(line: instrumentLine("request_start").replacingOccurrences(of: "{", with: "[", options: .anchored))

        XCTAssertEqual(sut.diagnostics.modelLinesRead, 4)
        XCTAssertEqual(sut.diagnostics.linesUsed, 0)
    }

    func test_modelLinesRead_leavesOutContextSizeAndOtherLines() {
        var sut = makeLogParser()

        _ = sut.parse(line: contextSizeLine("Fetched context size: 4096"))
        _ = sut.parse(line: logLine(category: "LanguageModelSession", message: "anything"))
        _ = sut.parse(line: logLine(category: "InstrumentSignpost", message: "anything"))
        _ = sut.parse(line: logLine(subsystem: "com.example", message: "anything"))
        _ = sut.parse(line: "Filtering the log data using \"subsystem == \"com.apple.FoundationModels\"\"")
        _ = sut.parse(line: "")

        XCTAssertEqual(sut.diagnostics.modelLinesRead, 0)
        XCTAssertEqual(sut.diagnostics.linesRead, 6)
    }

    func test_modelLinesDecoded_countsTheModelLinesThatDecodeWhetherOrNotTheyGiveEvents() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start"))
        _ = sut.parse(line: logLine(message: "no separator"))
        _ = sut.parse(line: logLine(category: "session", message: "SessionID=S", signpostName: "ToolCalling", signpostType: "begin"))
        _ = sut.parse(line: logLine(pid: nil))
        _ = sut.parse(line: logLine(timestamp: "2026-10-11T17:44:44Z"))
        _ = sut.parse(line: contextSizeLine("Fetched context size: 4096"))
        _ = sut.parse(
            line: "Filtering the log data using \"subsystem == \"com.apple.FoundationModels\" AND category IN {\"Instrument\", \"session\"}\"")

        XCTAssertEqual(sut.diagnostics.modelLinesDecoded, 3)
        XCTAssertEqual(sut.diagnostics.modelLinesRead, 6)
    }
}

import BrimCore
import Synchronization
import XCTest

final class FoundationModelsLogParserLineTests: XCTestCase {
    func test_parse_stampsTheLogSourceTheLineTimeAndTheOrigin() {
        var sut = makeLogParser(udid: "SIM-A", bundleIdentifier: { $0 == anyAppPath ? "com.example.Sample" : nil })

        let events = sut.parse(line: logLine(pid: 42, timestamp: "2026-10-11 17:44:44.112215+0100"))

        XCTAssertEqual(
            events,
            [
                Event(
                    timestamp: 1_791_737_084_112.215, source: .log,
                    origin: Event.Origin(udid: "SIM-A", pid: 42, bundleID: "com.example.Sample", process: "Sample"),
                    payload: .requestStarted(Event.RequestStarted(session: "SESSION-1", request: "TURN-1")))
            ])
    }

    func test_parse_leavesOutWhatThePathDoesNotGive() {
        var sut = makeLogParser()

        XCTAssertEqual(sut.parse(line: logLine()).map(\.origin), [Event.Origin(udid: anyUDID, pid: 100, process: "Sample")])
        XCTAssertEqual(sut.parse(line: logLine(processImagePath: nil)).map(\.origin), [Event.Origin(udid: anyUDID, pid: 100)])
    }

    func test_parse_looksUpTheBundleIdentifierOnlyForLinesThatGiveEvents() {
        let lookups = LookupCounter()
        var sut = makeLogParser(bundleIdentifier: { _ in lookups.record() })

        _ = sut.parse(line: contextSizeLine("Fetched context size: 4096"))
        _ = sut.parse(line: instrumentLine("response_start"))
        _ = sut.parse(line: instrumentLine("request_start"))

        XCTAssertEqual(lookups.count, 1)
    }

    func test_parse_ignoresLinesItCannotRead() {
        let ignored = [
            logLine(subsystem: "com.apple.other", message: "com.apple.other"),
            "not json com.apple.FoundationModels",
            "[\"com.apple.FoundationModels\"]",
            logLine(pid: nil),
            logLine(message: nil),
            logLine(timestamp: nil),
            logLine(timestamp: "2026-10-11T17:44:44Z"),
        ]
        var sut = makeLogParser()

        for line in ignored {
            XCTAssertEqual(sut.parse(line: line), [], line)
        }
        XCTAssertEqual(sut.diagnostics.linesRead, ignored.count)
        XCTAssertEqual(sut.diagnostics.linesUsed, 0)
    }

    func test_parse_ignoresTheStreamsBannerTrailerAndBlankLines() {
        var sut = makeLogParser()

        XCTAssertEqual(sut.parse(line: "Filtering the log data using \"subsystem == \\\"com.apple.FoundationModels\\\"\""), [])
        XCTAssertEqual(sut.parse(line: "{\"count\":12,\"finished\":1}"), [])
        XCTAssertEqual(sut.parse(line: ""), [])
    }

    func test_parse_ignoresOtherCategoriesAndSignposts() {
        let ignored = [
            logLine(category: "InstrumentSignpost"),
            logLine(category: "session", message: "SessionID=S RequestID=R", signpostName: "ToolCalling", signpostType: "begin"),
            logLine(subsystem: "com.apple.FoundationModels.extra"),
        ]
        var sut = makeLogParser()

        for line in ignored {
            XCTAssertEqual(sut.parse(line: line), [], line)
        }
    }

    func test_parse_countsLinesReadAndLinesThatGaveEvents() {
        var sut = makeLogParser()

        _ = sut.parse(line: logLine())
        _ = sut.parse(line: "")
        _ = sut.parse(line: logLine())

        XCTAssertEqual(sut.diagnostics.linesRead, 3)
        XCTAssertEqual(sut.diagnostics.linesUsed, 2)
    }
}

private final class LookupCounter: Sendable {
    private let calls = Mutex(0)

    var count: Int { calls.withLock { $0 } }

    func record() -> String? {
        calls.withLock { $0 += 1 }
        return nil
    }
}

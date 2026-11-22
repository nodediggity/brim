import XCTest
import BrimCore

final class EventStreamMapperTests: XCTestCase {
    func test_map_deliversNothingFromEmptyInput() {
        XCTAssertEqual(EventStreamMapper.map(Data()), EventStreamMapper.Decoded(events: [], errors: []))
    }

    func test_map_deliversEventsInOrderWithOrWithoutAFinalNewline() {
        let lines = [sessionEndedLine("4242-1"), sessionEndedLine("4242-2")]
        let expected = [sessionEnded("4242-1"), sessionEnded("4242-2")]

        XCTAssertEqual(EventStreamMapper.map(ndjson(lines.joined(separator: "\n") + "\n")).events, expected)
        XCTAssertEqual(EventStreamMapper.map(ndjson(lines.joined(separator: "\n"))).events, expected)
    }

    func test_map_acceptsCRLFLineEndings() {
        let decoded = EventStreamMapper.map(ndjson(sessionEndedLine("4242-1") + "\r\n" + sessionEndedLine("4242-2") + "\r\n"))

        XCTAssertEqual(decoded.events, [sessionEnded("4242-1"), sessionEnded("4242-2")])
        XCTAssertEqual(decoded.errors, [])
    }

    func test_map_skipsBlankLinesButCountsThemAndCarriesOnPastBadLines() {
        let input = ndjson([
            sessionEndedLine("4242-1"),                                        // 1
            "",                                                                // 2
            "not json",                                                        // 3
            " \t\r",                                                           // 4
            #"{"v":2}"#,                                                       // 5
            sessionEndedLine("4242-2"),                                        // 6
        ].joined(separator: "\n") + "\n") + Data([0xFF, 0xFE, 0x0A])           // 7
            + ndjson(makeLine(type: "request.started", data: #"{"session":"4242-1"}"#)) // 8

        let decoded = EventStreamMapper.map(input)

        XCTAssertEqual(decoded.events, [sessionEnded("4242-1"), sessionEnded("4242-2")])
        XCTAssertEqual(decoded.errors.map(\.line), [3, 5, 7, 8])
        XCTAssertEqual(decoded.errors.dropFirst().map(\.reason), [
            .unsupportedVersion(2),
            .invalidUTF8,
            .malformed("missing key 'request' at data"),
        ])
        guard case .malformed = decoded.errors.first?.reason else {
            return XCTFail("Expected line 3 to be malformed, got \(String(describing: decoded.errors.first))")
        }
    }

    func test_lineError_describesItselfAsTheSpecWords() {
        XCTAssertEqual(EventStreamMapper.LineError(line: 7, reason: .invalidUTF8).description, "line 7: invalid UTF-8")
        XCTAssertEqual(EventStreamMapper.LineError(line: 5, reason: .unsupportedVersion(2)).description, "line 5: unsupported schema version 2")
        XCTAssertEqual(EventStreamMapper.LineError(line: 8, reason: .malformed("missing key 'request' at data")).description, "line 8: missing key 'request' at data")
    }

    // MARK: - Helpers

    private func sessionEndedLine(_ session: String) -> String {
        makeLine(type: "session.ended", data: #"{"session":"\#(session)"}"#)
    }

    private func sessionEnded(_ session: SessionID) -> Event {
        makeEvent(.sessionEnded(.init(session: session)))
    }

    private func ndjson(_ text: String) -> Data {
        Data(text.utf8)
    }
}

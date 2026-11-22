import XCTest
import BrimCore

final class EventMapperTests: XCTestCase {
    func test_map_throwsInvalidUTF8OnBytesThatAreNotUTF8() {
        let line = Data(#"{"v":1,"ts":1,"source":"probe","origin":{"pid":1},"type":"x"#.utf8) + Data([0xFF, 0xFE]) + Data(#""}"#.utf8)

        XCTAssertThrowsError(try EventMapper.map(line)) { error in
            XCTAssertEqual(error as? EventMapper.Error, .invalidUTF8)
        }
    }

    func test_map_throwsInvalidUTF8OnUTF16TextWithoutAByteOrderMark() throws {
        let text = #"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"session.ended","data":{"session":"4242-1"}}"#

        for encoding in [String.Encoding.utf16LittleEndian, .utf16BigEndian] {
            let line = try XCTUnwrap(text.data(using: encoding))

            XCTAssertThrowsError(try EventMapper.map(line), "for \(encoding)") { error in
                XCTAssertEqual(error as? EventMapper.Error, .invalidUTF8, "for \(encoding)")
            }
        }
    }

    func test_map_throwsMalformedOnInputThatIsNotAJSONObject() {
        for text in ["", "not json", "[1,2]", "42", #""text""#, "null", #"{"v":1"#] {
            XCTAssertThrowsError(try EventMapper.map(Data(text.utf8)), "for \(text)") { error in
                guard case .malformed = error as? EventMapper.Error else {
                    return XCTFail("Expected malformed for \(text), got \(error)")
                }
            }
        }
    }

    func test_map_throwsMalformedNamingTheMissingEnvelopeKey() {
        let expected: [(line: String, detail: String)] = [
            (#"{"ts":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, "missing key 'v'"),
            (#"{"v":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, "missing key 'ts'"),
            (#"{"v":1,"ts":1,"origin":{"pid":1},"type":"x"}"#, "missing key 'source'"),
            (#"{"v":1,"ts":1,"source":"probe","type":"x"}"#, "missing key 'origin'"),
            (#"{"v":1,"ts":1,"source":"probe","origin":{},"type":"x"}"#, "missing key 'pid' at origin"),
            (#"{"v":1,"ts":1,"source":"probe","origin":{"pid":1}}"#, "missing key 'type'"),
        ]

        for (line, detail) in expected {
            XCTAssertThrowsError(try EventMapper.map(Data(line.utf8)), "for \(line)") { error in
                XCTAssertEqual(error as? EventMapper.Error, .malformed(detail), "for \(line)")
            }
        }
    }

    func test_map_throwsUnsupportedVersionOnAnyVersionOtherThanOne() {
        let expected: [(line: String, version: Int)] = [
            (#"{"v":2,"ts":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, 2),
            (#"{"v":2}"#, 2),
            (#"{"v":0,"ts":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, 0),
            (#"{"v":-1,"ts":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, -1),
        ]

        for (line, version) in expected {
            XCTAssertThrowsError(try EventMapper.map(Data(line.utf8)), "for \(line)") { error in
                XCTAssertEqual(error as? EventMapper.Error, .unsupportedVersion(version), "for \(line)")
            }
        }
    }

    func test_map_decodesTheEnvelopeAtVersionOne() throws {
        let line = #"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"x"}"#

        let event = try EventMapper.map(Data(line.utf8))

        XCTAssertEqual(event, Event(timestamp: 1_760_178_000_123, source: .probe, origin: .init(pid: 4242), payload: .unknown(type: "x")))
    }

    func test_map_toleratesWhitespaceAroundTheObjectAndATrailingCarriageReturn() throws {
        let object = #"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"session.ended","data":{"session":"4242-1"}}"#

        for line in [object + "\r", "  " + object + " \t", "\t" + object + "\r\n", " " + object + " \r"] {
            XCTAssertEqual(
                try EventMapper.map(Data(line.utf8)),
                makeEvent(.sessionEnded(.init(session: "4242-1"))),
                "for \(line.debugDescription)")
        }
    }

    func test_map_decodesTheEnvelopeOriginTimestampAndSource() throws {
        let line = #"{"v":1,"ts":1791881039194.4329,"source":"trace.v2","origin":{"udid":"5A1B-UDID","pid":4242,"bundleID":"com.example.Sample","process":"Sample"},"type":"session.ended","data":{"session":"4242-1"}}"#

        let event = try EventMapper.map(Data(line.utf8))

        XCTAssertEqual(event.timestamp, 1_791_881_039_194.4329)
        XCTAssertEqual(event.source, Event.SourceKind(rawValue: "trace.v2"))
        XCTAssertEqual(event.origin, Event.Origin(udid: "5A1B-UDID", pid: 4242, bundleID: "com.example.Sample", process: "Sample"))
    }

    func test_map_decodesSessionStarted() throws {
        let full = #"{"session":"4242-1","model":"system","contextSize":4096,"toolCount":2,"instructionsTokens":120}"#
        let minimal = #"{"session":"4242-1"}"#

        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "session.started", data: full)),
            makeEvent(.sessionStarted(.init(session: "4242-1", model: "system", contextSize: 4096, toolCount: 2, instructionsTokens: 120))))
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "session.started", data: minimal)),
            makeEvent(.sessionStarted(.init(session: "4242-1"))))
    }

    func test_map_decodesSessionEndedAndRequestStarted() throws {
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "session.ended", data: #"{"session":"4242-1"}"#)),
            makeEvent(.sessionEnded(.init(session: "4242-1"))))
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "request.started", data: #"{"session":"4242-1","request":"4242-1-3"}"#)),
            makeEvent(.requestStarted(.init(session: "4242-1", request: "4242-1-3"))))
    }

    func test_map_decodesRequestCompleted() throws {
        let full = #"{"session":"4242-1","request":"4242-1-3","usage":{"input":310,"cached":200,"output":42,"total":352,"exactness":"exact"},"timing":{"durationMs":812.5,"ttftMs":140},"contextSize":4096,"text":{"prompt":"Hi","response":"Hello","truncated":true}}"#
        let minimal = #"{"session":"4242-1","request":"4242-1-3"}"#

        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "request.completed", data: full)),
            makeEvent(.requestCompleted(.init(
                session: "4242-1",
                request: "4242-1-3",
                usage: .init(input: 310, cached: 200, output: 42, total: 352, exactness: .exact),
                timing: .init(durationMs: 812.5, ttftMs: 140),
                contextSize: 4096,
                text: .init(prompt: "Hi", response: "Hello", truncated: true)))))
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "request.completed", data: minimal)),
            makeEvent(.requestCompleted(.init(session: "4242-1", request: "4242-1-3"))))
    }

    func test_map_decodesRequestCompletedTextWithoutTruncatedAsNotTruncated() throws {
        let data = #"{"session":"4242-1","request":"4242-1-3","text":{"prompt":"Hi"}}"#

        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "request.completed", data: data)),
            makeEvent(.requestCompleted(.init(session: "4242-1", request: "4242-1-3", text: .init(prompt: "Hi", truncated: false)))))
    }

    func test_map_decodesTextWithNeitherPromptNorResponseAsNoText() throws {
        for text in ["{}", #"{"truncated":true}"#] {
            let data = #"{"session":"4242-1","request":"4242-1-3","text":\#(text)}"#

            XCTAssertEqual(
                try EventMapper.map(makeLine(type: "request.completed", data: data)),
                makeEvent(.requestCompleted(.init(session: "4242-1", request: "4242-1-3"))),
                "for text \(text)")
        }
    }

    func test_map_throwsMalformedOnAnUnknownExactness() {
        let line = makeLine(type: "request.completed", data: #"{"session":"4242-1","request":"4242-1-3","usage":{"total":352,"exactness":"precise"}}"#)

        XCTAssertThrowsError(try EventMapper.map(line)) { error in
            guard case let .malformed(detail) = error as? EventMapper.Error else {
                return XCTFail("Expected malformed, got \(error)")
            }
            XCTAssertTrue(detail.hasSuffix(" at data.usage.exactness"), "detail: \(detail)")
        }
    }

    func test_map_throwsMalformedOnUsageWithoutExactness() {
        let line = makeLine(type: "request.completed", data: #"{"session":"4242-1","request":"4242-1-3","usage":{"total":352}}"#)

        XCTAssertThrowsError(try EventMapper.map(line)) { error in
            XCTAssertEqual(error as? EventMapper.Error, .malformed("missing key 'exactness' at data.usage"))
        }
    }

    func test_map_decodesTranscriptMeasured() throws {
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "transcript.measured", data: #"{"session":"4242-1","tokens":1234,"entries":7,"exactness":"counted"}"#)),
            makeEvent(.transcriptMeasured(.init(session: "4242-1", tokens: 1234, entries: 7, exactness: .counted))))
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "transcript.measured", data: #"{"session":"4242-1","tokens":1234,"exactness":"counted"}"#)),
            makeEvent(.transcriptMeasured(.init(session: "4242-1", tokens: 1234, exactness: .counted))))
    }

    func test_map_decodesSetupMeasured() throws {
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "setup.measured", data: #"{"session":"4242-1","instructions":95,"toolDefinitions":210,"toolCount":2,"outputFormat":38,"exactness":"counted"}"#)),
            makeEvent(.setupMeasured(.init(session: "4242-1", instructions: 95, toolDefinitions: 210, toolCount: 2, outputFormat: 38, exactness: .counted))))
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "setup.measured", data: #"{"session":"4242-1","exactness":"counted"}"#)),
            makeEvent(.setupMeasured(.init(session: "4242-1", exactness: .counted))))
    }

    func test_map_decodesContextExceeded() throws {
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "context.exceeded", data: #"{"session":"4242-1","tokenCount":4102,"contextSize":4096}"#)),
            makeEvent(.contextExceeded(.init(session: "4242-1", tokenCount: 4102, contextSize: 4096))))
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "context.exceeded", data: "{}")),
            makeEvent(.contextExceeded(.init())))
    }

    func test_map_throwsMalformedOnContextExceededWithoutData() {
        let line = Data(#"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"context.exceeded"}"#.utf8)

        XCTAssertThrowsError(try EventMapper.map(line)) { error in
            XCTAssertEqual(error as? EventMapper.Error, .malformed("missing key 'data'"))
        }
    }

    func test_map_decodesProbeStatusInEachState() throws {
        let states: [(wire: String, state: Event.ProbeStatus.State)] = [
            ("loaded", .loaded), ("hooked", .hooked), ("degraded", .degraded), ("disabled", .disabled),
        ]

        for (wire, state) in states {
            XCTAssertEqual(
                try EventMapper.map(makeLine(type: "probe.status", data: #"{"state":"\#(wire)"}"#)),
                makeEvent(.probeStatus(.init(state: state))))
        }
        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "probe.status", data: #"{"state":"degraded","detail":"usage unavailable","runtime":"iOS 27.1","dropped":3}"#)),
            makeEvent(.probeStatus(.init(state: .degraded, detail: "usage unavailable", runtime: "iOS 27.1", dropped: 3))))
    }

    func test_map_throwsMalformedOnAnUnknownProbeState() {
        let line = makeLine(type: "probe.status", data: #"{"state":"sleeping"}"#)

        XCTAssertThrowsError(try EventMapper.map(line)) { error in
            guard case let .malformed(detail) = error as? EventMapper.Error else {
                return XCTFail("Expected malformed, got \(error)")
            }
            XCTAssertTrue(detail.hasSuffix(" at data.state"), "detail: \(detail)")
        }
    }

    func test_map_keepsAnUnknownTypeWithAnyDataOrNone() throws {
        for data in [#"{"prompt":"secret"}"#, "[1,2]", #""text""#, "null"] {
            XCTAssertEqual(
                try EventMapper.map(makeLine(type: "tool.called", data: data)),
                makeEvent(.unknown(type: "tool.called")),
                "for data \(data)")
        }

        let withoutData = Data(#"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"tool.called"}"#.utf8)
        XCTAssertEqual(try EventMapper.map(withoutData), makeEvent(.unknown(type: "tool.called")))
    }

    func test_map_ignoresUnknownKeysAtEveryLevel() throws {
        let line = Data(#"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242,"thread":7},"type":"request.completed","data":{"session":"4242-1","request":"4242-1-3","usage":{"total":352,"exactness":"exact","reasoning":12},"retries":0},"seq":99}"#.utf8)

        XCTAssertEqual(
            try EventMapper.map(line),
            makeEvent(.requestCompleted(.init(session: "4242-1", request: "4242-1-3", usage: .init(total: 352, exactness: .exact)))))
    }

    func test_map_throwsMalformedNamingANegativeCount() {
        let expected: [(type: String, data: String, detail: String)] = [
            ("session.started", #"{"session":"4242-1","contextSize":-1}"#, "negative value at data.contextSize"),
            ("session.started", #"{"session":"4242-1","toolCount":-1}"#, "negative value at data.toolCount"),
            ("session.started", #"{"session":"4242-1","instructionsTokens":-1}"#, "negative value at data.instructionsTokens"),
            ("request.completed", #"{"session":"4242-1","request":"4242-1-3","usage":{"input":-1,"exactness":"exact"}}"#, "negative value at data.usage.input"),
            ("request.completed", #"{"session":"4242-1","request":"4242-1-3","usage":{"cached":-1,"exactness":"exact"}}"#, "negative value at data.usage.cached"),
            ("request.completed", #"{"session":"4242-1","request":"4242-1-3","usage":{"output":-1,"exactness":"exact"}}"#, "negative value at data.usage.output"),
            ("request.completed", #"{"session":"4242-1","request":"4242-1-3","usage":{"total":-1,"exactness":"exact"}}"#, "negative value at data.usage.total"),
            ("request.completed", #"{"session":"4242-1","request":"4242-1-3","contextSize":-1}"#, "negative value at data.contextSize"),
            ("transcript.measured", #"{"session":"4242-1","tokens":-1,"exactness":"counted"}"#, "negative value at data.tokens"),
            ("transcript.measured", #"{"session":"4242-1","tokens":1,"entries":-1,"exactness":"counted"}"#, "negative value at data.entries"),
            ("setup.measured", #"{"session":"4242-1","instructions":-1,"exactness":"counted"}"#, "negative value at data.instructions"),
            ("setup.measured", #"{"session":"4242-1","toolDefinitions":-1,"exactness":"counted"}"#, "negative value at data.toolDefinitions"),
            ("setup.measured", #"{"session":"4242-1","toolCount":-1,"exactness":"counted"}"#, "negative value at data.toolCount"),
            ("setup.measured", #"{"session":"4242-1","outputFormat":-1,"exactness":"counted"}"#, "negative value at data.outputFormat"),
            ("context.exceeded", #"{"tokenCount":-1}"#, "negative value at data.tokenCount"),
            ("context.exceeded", #"{"contextSize":-1}"#, "negative value at data.contextSize"),
            ("probe.status", #"{"state":"hooked","dropped":-1}"#, "negative value at data.dropped"),
        ]

        for (type, data, detail) in expected {
            XCTAssertThrowsError(try EventMapper.map(makeLine(type: type, data: data)), "for \(data)") { error in
                XCTAssertEqual(error as? EventMapper.Error, .malformed(detail), "for \(type) \(data)")
            }
        }
    }

    func test_map_acceptsZeroCountsAndNegativeDurations() throws {
        let data = #"{"session":"4242-1","request":"4242-1-3","usage":{"input":0,"output":0,"exactness":"exact"},"timing":{"durationMs":-2.5,"ttftMs":-1}}"#

        XCTAssertEqual(
            try EventMapper.map(makeLine(type: "request.completed", data: data)),
            makeEvent(.requestCompleted(.init(
                session: "4242-1",
                request: "4242-1-3",
                usage: .init(input: 0, output: 0, exactness: .exact),
                timing: .init(durationMs: -2.5, ttftMs: -1)))))
    }

    func test_map_throwsMalformedOnAMeasurementWithoutItsRequiredKeys() {
        let expected: [(type: String, data: String, detail: String)] = [
            ("transcript.measured", #"{"session":"4242-1","exactness":"counted"}"#, "missing key 'tokens' at data"),
            ("transcript.measured", #"{"session":"4242-1","tokens":1234}"#, "missing key 'exactness' at data"),
            ("setup.measured", #"{"session":"4242-1","instructions":95}"#, "missing key 'exactness' at data"),
        ]

        for (type, data, detail) in expected {
            XCTAssertThrowsError(try EventMapper.map(makeLine(type: type, data: data)), "for \(data)") { error in
                XCTAssertEqual(error as? EventMapper.Error, .malformed(detail), "for \(type) \(data)")
            }
        }
    }

    func test_map_throwsMalformedNamingTheMissingPayloadKey() {
        let line = makeLine(type: "request.started", data: #"{"session":"4242-1"}"#)

        XCTAssertThrowsError(try EventMapper.map(line)) { error in
            XCTAssertEqual(error as? EventMapper.Error, .malformed("missing key 'request' at data"))
        }
    }

    func test_map_throwsMalformedOnAKnownTypeWithoutData() {
        let line = Data(#"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"session.started"}"#.utf8)

        XCTAssertThrowsError(try EventMapper.map(line)) { error in
            XCTAssertEqual(error as? EventMapper.Error, .malformed("missing key 'data'"))
        }
    }

    // MARK: - Helpers

    private func makeLine(type: String, data: String) -> Data {
        Data(#"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"\#(type)","data":\#(data)}"#.utf8)
    }

    private func makeEvent(_ payload: Event.Payload) -> Event {
        Event(timestamp: 1_760_178_000_123, source: .probe, origin: .init(pid: 4242), payload: payload)
    }
}

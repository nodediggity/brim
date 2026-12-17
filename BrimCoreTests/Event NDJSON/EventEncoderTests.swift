import BrimCore
import XCTest

final class EventEncoderTests: XCTestCase {
    func test_encode_writesTheSpecExampleLinesByteForByte() throws {
        let expected: [(payload: Event.Payload, line: String)] = [
            (
                .sessionStarted(.init(session: "4242-1", model: "system", contextSize: 4096, toolCount: 1, instructionsTokens: 118)),
                #"{"data":{"contextSize":4096,"instructionsTokens":118,"model":"system","session":"4242-1","toolCount":1},\#(origin),"source":"probe","ts":1760178000123,"type":"session.started","v":1}"#
            ),
            (
                .sessionEnded(.init(session: "4242-1")),
                #"{"data":{"session":"4242-1"},\#(origin),"source":"probe","ts":1760178000123,"type":"session.ended","v":1}"#
            ),
            (
                .requestStarted(.init(session: "4242-1", request: "4242-1-3")),
                #"{"data":{"request":"4242-1-3","session":"4242-1"},\#(origin),"source":"probe","ts":1760178000123,"type":"request.started","v":1}"#
            ),
            (
                .requestCompleted(
                    .init(
                        session: "4242-1",
                        request: "4242-1-3",
                        usage: .init(input: 812, cached: 512, output: 140, total: 952, exactness: .exact),
                        timing: .init(durationMs: 1830, ttftMs: 420),
                        contextSize: 4096,
                        text: .init(prompt: "Hi \"there\"\n", response: "Hello", truncated: true))),
                #"{"data":{"contextSize":4096,"request":"4242-1-3","session":"4242-1","text":{"prompt":"Hi \"there\"\n","response":"Hello","truncated":true},"timing":{"durationMs":1830,"ttftMs":420},"usage":{"cached":512,"exactness":"exact","input":812,"output":140,"total":952}},\#(origin),"source":"probe","ts":1760178000123,"type":"request.completed","v":1}"#
            ),
            (
                .requestCompleted(.init(session: "4242-1", request: "4242-1-3")),
                #"{"data":{"request":"4242-1-3","session":"4242-1"},\#(origin),"source":"probe","ts":1760178000123,"type":"request.completed","v":1}"#
            ),
            (
                .transcriptMeasured(.init(session: "4242-1", tokens: 1234, entries: 7, exactness: .counted)),
                #"{"data":{"entries":7,"exactness":"counted","session":"4242-1","tokens":1234},\#(origin),"source":"probe","ts":1760178000123,"type":"transcript.measured","v":1}"#
            ),
            (
                .setupMeasured(
                    .init(session: "4242-1", instructions: 412, toolDefinitions: 286, toolCount: 1, outputFormat: 341, exactness: .counted)),
                #"{"data":{"exactness":"counted","instructions":412,"outputFormat":341,"session":"4242-1","toolCount":1,"toolDefinitions":286},\#(origin),"source":"probe","ts":1760178000123,"type":"setup.measured","v":1}"#
            ),
            (
                .contextExceeded(.init(session: "4242-1", tokenCount: 4102, contextSize: 4096)),
                #"{"data":{"contextSize":4096,"session":"4242-1","tokenCount":4102},\#(origin),"source":"probe","ts":1760178000123,"type":"context.exceeded","v":1}"#
            ),
            (
                .probeStatus(
                    .init(
                        state: .degraded, detail: "symbol not found: $s16FoundationModels20LanguageModelSessionC", runtime: "iOS 27.1 (25B…)",
                        dropped: 0)),
                #"{"data":{"detail":"symbol not found: $s16FoundationModels20LanguageModelSessionC","dropped":0,"runtime":"iOS 27.1 (25B…)","state":"degraded"},\#(origin),"source":"probe","ts":1760178000123,"type":"probe.status","v":1}"#
            ),
        ]

        for (payload, line) in expected {
            XCTAssertEqual(try encoded(makeSampleEvent(payload)), line)
        }
    }

    func test_encode_writesAnUnknownTypeWithoutData() throws {
        let event = makeEvent(.unknown(type: "session.paused"))

        XCTAssertEqual(try encoded(event), #"{"origin":{"pid":4242},"source":"probe","ts":1760178000123,"type":"session.paused","v":1}"#)
    }

    func test_encode_writesFailedOnlyWhenTrue() throws {
        let failed = makeSampleEvent(.requestCompleted(.init(session: "4242-1", request: "4242-1-3", failed: true)))
        let succeeded = makeSampleEvent(.requestCompleted(.init(session: "4242-1", request: "4242-1-3")))

        XCTAssertEqual(
            try encoded(failed),
            #"{"data":{"failed":true,"request":"4242-1-3","session":"4242-1"},\#(origin),"source":"probe","ts":1760178000123,"type":"request.completed","v":1}"#
        )
        XCTAssertEqual(
            try encoded(succeeded),
            #"{"data":{"request":"4242-1-3","session":"4242-1"},\#(origin),"source":"probe","ts":1760178000123,"type":"request.completed","v":1}"#)
    }

    func test_encode_leavesOutTruncatedWhenFalse() throws {
        let event = makeSampleEvent(.requestCompleted(.init(session: "4242-1", request: "4242-1-3", text: .init(prompt: "Hi", truncated: false))))

        XCTAssertEqual(
            try encoded(event),
            #"{"data":{"request":"4242-1-3","session":"4242-1","text":{"prompt":"Hi"}},\#(origin),"source":"probe","ts":1760178000123,"type":"request.completed","v":1}"#
        )
    }

    func test_encode_leavesOutTextWithNeitherPromptNorResponse() throws {
        for text in [Event.RequestText(), Event.RequestText(truncated: true)] {
            let event = makeSampleEvent(.requestCompleted(.init(session: "4242-1", request: "4242-1-3", text: text)))

            XCTAssertEqual(
                try encoded(event),
                #"{"data":{"request":"4242-1-3","session":"4242-1"},\#(origin),"source":"probe","ts":1760178000123,"type":"request.completed","v":1}"#
            )
        }
    }

    func test_encode_doesNotEscapeForwardSlashes() throws {
        let event = makeSampleEvent(.probeStatus(.init(state: .hooked, detail: "/usr/lib/swift")))

        XCTAssertEqual(
            try encoded(event),
            #"{"data":{"detail":"/usr/lib/swift","state":"hooked"},\#(origin),"source":"probe","ts":1760178000123,"type":"probe.status","v":1}"#)
    }

    func test_fractionalTimestampsAndDurations_surviveARoundTripExactly() throws {
        let line =
            #"{"data":{"request":"4242-1-3","session":"4242-1","timing":{"durationMs":812.25,"ttftMs":0.1}},"origin":{"pid":4242},"source":"probe","ts":1791881039194.4329,"type":"request.completed","v":1}"#

        let event = try EventMapper.map(Data(line.utf8))

        XCTAssertEqual(try encoded(event), line)
        XCTAssertEqual(try EventMapper.map(EventEncoder.encode(event)), event)
        XCTAssertEqual(event.timestamp, 1_791_881_039_194.4329)
    }

    func test_encodeSequence_endsEveryEventWithANewlineIncludingTheLast() throws {
        let first = makeSampleEvent(.sessionEnded(.init(session: "4242-1")))
        let second = makeSampleEvent(.sessionEnded(.init(session: "4242-2")))

        let ndjson = try EventEncoder.encode([first, second])

        XCTAssertEqual(ndjson, try EventEncoder.encode(first) + Data("\n".utf8) + EventEncoder.encode(second) + Data("\n".utf8))
    }

    func test_encodeSequence_writesNothingForNoEvents() throws {
        XCTAssertEqual(try EventEncoder.encode([Event]()), Data())
    }

    // MARK: - Helpers

    private let origin =
        #""origin":{"bundleID":"com.example.Sample","pid":4242,"process":"SignalSample","udid":"8A1F0C3E-0000-4000-8000-000000000001"}"#

    private func makeSampleEvent(_ payload: Event.Payload) -> Event {
        makeEvent(
            payload, origin: .init(udid: "8A1F0C3E-0000-4000-8000-000000000001", pid: 4242, bundleID: "com.example.Sample", process: "SignalSample"))
    }

    private func encoded(_ event: Event) throws -> String {
        String(decoding: try EventEncoder.encode(event), as: UTF8.self)
    }
}

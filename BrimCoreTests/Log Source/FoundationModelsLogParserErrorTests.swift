import BrimCore
import XCTest

final class FoundationModelsLogParserErrorTests: XCTestCase {
    func test_responseError_reportingAnOverflow_givesTheOverflowThenTheCompletedRequestAtTheSameTime() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start", session: "S", request: "R", at: 0))
        let events = sut.parse(
            line: instrumentLine(
                "response_error",
                data: [
                    "deltasCount": "51", "errorMessage": "The session's transcript exceeded the model's context size.",
                ], session: "S", request: "R", at: 700))

        XCTAssertEqual(
            events.map(\.payload),
            [
                .contextExceeded(Event.ContextExceeded(session: "S")),
                makeRequestCompleted("S", "R", timing: Event.RequestTiming(durationMs: 700)),
            ])
        XCTAssertEqual(events.map(\.timestamp), [logBaseTime + 700, logBaseTime + 700])
    }

    func test_responseError_readsAnOverflowFromEitherPhraseInAnyCase() {
        var sut = makeLogParser()

        for message in ["exceeded the Context Window", "CONTEXT SIZE exceeded"] {
            XCTAssertEqual(
                sut.parse(line: instrumentLine("response_error", data: ["errorMessage": message])).map(\.type),
                ["context.exceeded", "request.completed"], message)
        }
    }

    func test_responseError_otherwise_givesOnlyTheCompletedRequest_failed_withoutUsage() {
        var sut = makeLogParser()

        for data: [String: Any]? in [
            ["errorMessage": "Model Catalog error: no underlying assets"], ["errorMessage": 4096], ["deltasCount": "0"], nil,
        ] {
            XCTAssertEqual(
                sut.parse(line: instrumentLine("response_error", data: data, session: "S", request: "R")).map(\.payload),
                [makeRequestCompleted("S", "R", failed: true)])
        }
    }

    func test_contextSize_isAbsentWhenNeitherTheHostNorTheLogGivesOne() {
        var sut = makeLogParser()

        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete"))), [nil])
    }

    func test_contextSize_comesFromTheLatestSizeTheProcessLogged() {
        var sut = makeLogParser()

        XCTAssertEqual(sut.parse(line: contextSizeLine("Fetched context size: 8192", pid: 1)), [])
        _ = sut.parse(line: contextSizeLine("Fetched context size: 4096", pid: 1, category: "Other"))
        _ = sut.parse(line: contextSizeLine("Fetched context size: 2048", pid: 2))

        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete", pid: 1))), [4096])
        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_error", data: ["errorMessage": "context size"], pid: 2))), [2048, 2048])
        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete", pid: 3))), [nil])
        XCTAssertEqual(sut.diagnostics.linesUsed, 3)
    }

    func test_contextSize_ignoresOtherMessages() {
        var sut = makeLogParser()

        _ = sut.parse(line: contextSizeLine("Fetched context size: 4096"))
        _ = sut.parse(line: contextSizeLine("Fetched context size: none"))
        _ = sut.parse(line: contextSizeLine("Context size: 1024"))

        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete"))), [4096])
    }

    func test_contextSize_ignoresSizesOfZeroOrLess() {
        var sut = makeLogParser()

        _ = sut.parse(line: contextSizeLine("Fetched context size: 4096"))
        _ = sut.parse(line: contextSizeLine("Fetched context size: 0"))
        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete"))), [4096])

        for hostSize in [0, -1] {
            sut.hostContextSize = hostSize
            XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete"))), [4096], "host size \(hostSize)")
        }
    }

    func test_contextSize_prefersTheHostsSizeFromTheNextLineOn() {
        var sut = makeLogParser()
        _ = sut.parse(line: contextSizeLine("Fetched context size: 8192"))

        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete"))), [8192])
        sut.hostContextSize = 4096
        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete"))), [4096])
        sut.hostContextSize = nil
        XCTAssertEqual(contextSizes(sut.parse(line: instrumentLine("response_complete"))), [8192])
    }

    // MARK: - Helpers

    private func contextSizes(_ events: [Event]) -> [Int?] {
        events.map { event in
            switch event.payload {
            case .requestCompleted(let completed): completed.contextSize
            case .contextExceeded(let exceeded): exceeded.contextSize
            default: -1
            }
        }
    }
}

import BrimCore
import XCTest

final class FoundationModelsLogParserRequestTests: XCTestCase {
    func test_requestStart_givesAStartedRequest() {
        var sut = makeLogParser()

        let payloads = sut.parse(line: instrumentLine("request_start", session: "S", request: "R")).map(\.payload)

        XCTAssertEqual(payloads, [makeRequestStarted("S", "R")])
    }

    func test_responseComplete_givesACompletedRequestWithExactUsage() {
        var sut = makeLogParser()

        let payloads = sut.parse(
            line: instrumentLine(
                "response_complete",
                data: [
                    "consumedTokenCount": "45", "cachedTokenCount": "5", "generatedTokenCount": "39", "thoughtTokenCount": "0",
                    "deltasCount": "36", "assets": "com.apple.fm.language.instruct_3b,0",
                ], session: "S", request: "R")
        ).map(\.payload)

        XCTAssertEqual(
            payloads,
            [
                makeRequestCompleted(
                    "S", "R", usage: Event.TokenUsage(input: 45, cached: 5, output: 39, total: 84, exactness: .exact))
            ])
    }

    func test_responseComplete_readsCountsAsStringsOrWholeNumbersOnly() {
        var sut = makeLogParser()

        let usage = completedUsage(
            sut.parse(
                line: instrumentLine(
                    "response_complete",
                    data: [
                        "consumedTokenCount": 45, "cachedTokenCount": 1.5, "generatedTokenCount": "4.0",
                    ])))

        XCTAssertEqual(usage, Event.TokenUsage(input: 45, exactness: .exact))
        XCTAssertEqual(
            completedUsage(sut.parse(line: instrumentLine("response_complete", data: ["consumedTokenCount": ["45"], "generatedTokenCount": true]))),
            Event.TokenUsage(exactness: .exact))
    }

    func test_responseComplete_readsNegativeCountsAsAbsent() {
        var sut = makeLogParser()

        XCTAssertEqual(
            completedUsage(
                sut.parse(
                    line: instrumentLine(
                        "response_complete", data: ["consumedTokenCount": "-1", "cachedTokenCount": -2, "generatedTokenCount": "39"]))),
            Event.TokenUsage(output: 39, exactness: .exact))
    }

    func test_responseComplete_readsLargeWholeNumbersExactly() {
        var sut = makeLogParser()

        XCTAssertEqual(
            completedUsage(sut.parse(line: instrumentLine("response_complete", data: ["consumedTokenCount": 9_007_199_254_740_993]))),
            Event.TokenUsage(input: 9_007_199_254_740_993, exactness: .exact))
    }

    func test_responseComplete_leavesTheTotalOutUnlessBothCountsAreThereAndAddUp() {
        var sut = makeLogParser()

        XCTAssertEqual(
            completedUsage(sut.parse(line: instrumentLine("response_complete", data: ["generatedTokenCount": "39"]))),
            Event.TokenUsage(output: 39, exactness: .exact))
        XCTAssertEqual(
            completedUsage(
                sut.parse(line: instrumentLine("response_complete", data: ["consumedTokenCount": "\(Int.max)", "generatedTokenCount": "1"]))),
            Event.TokenUsage(input: Int.max, output: 1, exactness: .exact))
    }

    func test_responseComplete_withNoCountsHasExactUsageWithNothingInIt() {
        var sut = makeLogParser()

        XCTAssertEqual(completedUsage(sut.parse(line: instrumentLine("response_complete", data: [:]))), Event.TokenUsage(exactness: .exact))
        XCTAssertEqual(completedUsage(sut.parse(line: instrumentLine("response_complete"))), Event.TokenUsage(exactness: .exact))
    }

    func test_responseComplete_timesTheRequestFromItsStartAndFirstResponse() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start", at: 0))
        _ = sut.parse(line: instrumentLine("response_start", at: 120))
        _ = sut.parse(line: instrumentLine("response_start", at: 300))
        let events = sut.parse(line: instrumentLine("response_complete", at: 900))

        XCTAssertEqual(completedTiming(events), Event.RequestTiming(durationMs: 900, ttftMs: 120))
    }

    func test_responseComplete_hasNoTimingWithoutAStart() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("response_start", at: 120))
        let events = sut.parse(line: instrumentLine("response_complete", at: 900))

        XCTAssertNil(completedTiming(events))
        XCTAssertEqual(events.count, 1)
    }

    func test_responseComplete_hasDurationOnlyWithoutAFirstResponse() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start", at: 0))

        XCTAssertEqual(completedTiming(sut.parse(line: instrumentLine("response_complete", at: 900))), Event.RequestTiming(durationMs: 900))
    }

    func test_requestStart_again_startsTheRequestAfresh() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start", at: 0))
        _ = sut.parse(line: instrumentLine("response_start", at: 100))
        _ = sut.parse(line: instrumentLine("request_start", at: 500))

        XCTAssertEqual(completedTiming(sut.parse(line: instrumentLine("response_complete", at: 900))), Event.RequestTiming(durationMs: 400))
    }

    func test_responseComplete_forgetsTheStartOnceComplete() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start", at: 0))
        _ = sut.parse(line: instrumentLine("response_complete", at: 900))

        XCTAssertNil(completedTiming(sut.parse(line: instrumentLine("response_complete", at: 1000))))
    }

    func test_requests_areTimedPerProcessAndRequest() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start", request: "R", pid: 1, at: 0))
        _ = sut.parse(line: instrumentLine("request_start", request: "R", pid: 2, at: 100))
        _ = sut.parse(line: instrumentLine("request_start", request: "Q", pid: 1, at: 200))

        XCTAssertEqual(
            completedTiming(sut.parse(line: instrumentLine("response_complete", request: "R", pid: 2, at: 1000))),
            Event.RequestTiming(durationMs: 900))
        XCTAssertEqual(
            completedTiming(sut.parse(line: instrumentLine("response_complete", request: "R", pid: 1, at: 1000))),
            Event.RequestTiming(durationMs: 1000))
        XCTAssertEqual(
            completedTiming(sut.parse(line: instrumentLine("response_complete", request: "Q", pid: 1, at: 1000))),
            Event.RequestTiming(durationMs: 800))
    }

    func test_requests_keepAtMost512StartsDroppingTheEarliest() {
        var sut = makeLogParser()

        _ = sut.parse(line: instrumentLine("request_start", request: "LATE", at: 5000))
        _ = sut.parse(line: instrumentLine("response_start", request: "UNSTARTED", at: 6000))
        for index in 0..<510 {
            _ = sut.parse(line: instrumentLine("request_start", request: "R\(index)", at: 1000 + index))
        }
        _ = sut.parse(line: instrumentLine("request_start", request: "NEW", at: 7000))
        _ = sut.parse(line: instrumentLine("request_start", request: "NEWER", at: 7001))

        XCTAssertNil(completedTiming(sut.parse(line: instrumentLine("response_complete", request: "UNSTARTED", at: 8000))))
        XCTAssertNil(completedTiming(sut.parse(line: instrumentLine("response_complete", request: "R0", at: 8000))))
        XCTAssertEqual(
            completedTiming(sut.parse(line: instrumentLine("response_complete", request: "R1", at: 8000))), Event.RequestTiming(durationMs: 6999))
        XCTAssertEqual(
            completedTiming(sut.parse(line: instrumentLine("response_complete", request: "LATE", at: 8000))), Event.RequestTiming(durationMs: 3000))
        XCTAssertEqual(
            completedTiming(sut.parse(line: instrumentLine("response_complete", request: "NEWER", at: 8000))), Event.RequestTiming(durationMs: 999))
    }

    func test_otherEvents_giveNothingAndAreNotUsed() {
        var sut = makeLogParser()

        XCTAssertEqual(sut.parse(line: instrumentLine("response_start")), [])
        XCTAssertEqual(sut.parse(line: instrumentLine("tool_call_start")), [])
        XCTAssertEqual(sut.diagnostics.linesUsed, 0)
    }

    // MARK: - Helpers

    private func completed(_ events: [Event], file: StaticString = #filePath, line: UInt = #line) -> Event.RequestCompleted? {
        let completed = completedRequests(events)
        guard events.count == 1, completed.count == 1 else {
            XCTFail("Expected one completed request, got \(events)", file: file, line: line)
            return nil
        }
        return completed.first
    }

    private func completedUsage(_ events: [Event], file: StaticString = #filePath, line: UInt = #line) -> Event.TokenUsage? {
        completed(events, file: file, line: line)?.usage
    }

    private func completedTiming(_ events: [Event], file: StaticString = #filePath, line: UInt = #line) -> Event.RequestTiming? {
        completed(events, file: file, line: line)?.timing
    }
}

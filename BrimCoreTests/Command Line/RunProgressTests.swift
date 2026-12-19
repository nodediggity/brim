import BrimCore
import XCTest

final class RunProgressTests: XCTestCase {
    func test_ending_comesOnceTheRequestsAskedForHaveFinishedAndSettled() {
        var sut = makeSUT(expecting: 2)
        sut.complete("r1", at: 1)
        XCTAssertNil(sut.ending(at: 5), "Expected to wait for the second request")

        sut.complete("r2", at: 6)

        XCTAssertNil(sut.ending(at: 6))
        XCTAssertNil(sut.ending(at: 8.9))
        XCTAssertEqual(sut.ending(at: 9), .requests)
    }

    func test_ending_waitsThroughAnyPauseForTheRequestsAskedFor() {
        var sut = makeSUT(expecting: 2)
        sut.complete("r1", at: 1)

        XCTAssertNil(sut.ending(at: 100))
    }

    func test_ending_withoutACountComesAfterTenQuietSeconds() {
        var sut = makeSUT()
        sut.complete("r1", at: 1)
        XCTAssertNil(sut.ending(at: 10.5))

        sut.apply(makeEvent(makeTranscriptMeasured("s1")), at: .seconds(10.5))

        XCTAssertNil(sut.ending(at: 20))
        XCTAssertEqual(sut.ending(at: 20.5), .quiet)
    }

    func test_ending_isNotQuietBeforeARequestFinishes() {
        var sut = makeSUT()
        XCTAssertNil(sut.ending(at: 60), "Expected to wait for a first request")

        sut.apply(makeEvent(makeRequestStarted("s1", "r1")), at: .seconds(61))

        XCTAssertNil(sut.ending(at: 100), "Expected to wait for the response")
    }

    func test_ending_isNotQuietWhileAnotherRequestWaits() {
        var sut = makeSUT()
        sut.complete("r1", at: 1)
        sut.apply(makeEvent(makeRequestStarted("s2", "r2")), at: .seconds(2))

        XCTAssertNil(sut.ending(at: 100))
    }

    func test_ending_comesOnceTheAppHasQuitAndItsLastEventsCouldArrive() {
        var sut = makeSUT(expecting: 3)
        sut.complete("r1", at: 1)

        XCTAssertNil(sut.ending(at: 2, appIsRunning: false))
        XCTAssertNil(sut.ending(at: 4.9, appIsRunning: false))
        XCTAssertEqual(sut.ending(at: 5, appIsRunning: false), .appQuit)
    }

    func test_ending_isTheRequestsWhenTheAppQuitAfterTheLast() {
        var sut = makeSUT(expecting: 1)
        sut.complete("r1", at: 1)

        XCTAssertNil(sut.ending(at: 1, appIsRunning: false))
        XCTAssertEqual(sut.ending(at: 4, appIsRunning: false), .requests)
    }

    func test_apply_ignoresOtherProcesses() {
        var sut = makeSUT(expecting: 1)

        sut.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: exact(79, 35)), origin: Event.Origin(pid: 7)), at: .seconds(1))

        XCTAssertEqual(sut.sessions, [])
        XCTAssertEqual(sut.finishedRequests, 0)
    }

    func test_apply_dropsCapturedTextUnlessAskedFor() {
        for captureText in [false, true] {
            var sut = RunProgress(pid: 4242, expectedRequests: 1, captureText: captureText)

            sut.apply(requestWithText(), at: .seconds(1))

            XCTAssertEqual(sut.sessions.map(\.hasCapturedText), [captureText])
        }
    }

    func test_finishedRequests_countsAToolLoopOnceItsCallReturns() throws {
        let events = try fixtureEvents("reconcile-ios27.2-tool-call")
        let returned = try XCTUnwrap(
            events.firstIndex { event in
                if case .requestCompleted = event.payload { event.source == .probe } else { false }
            })
        var sut = RunProgress(pid: try XCTUnwrap(events.first).origin.pid, expectedRequests: 1, captureText: false)

        for event in events[..<returned] { sut.apply(event, at: .seconds(1)) }
        XCTAssertGreaterThan(events[..<returned].count { $0.payload.type == "request.completed" }, 0, "Expected the log to complete it early")
        XCTAssertEqual(sut.finishedRequests, 0)

        sut.apply(events[returned], at: .seconds(2))
        XCTAssertEqual(sut.finishedRequests, 1)
    }

    func test_finishedRequests_leavesOutTheLogsRequestsOfASessionTheProbeReports() {
        var sut = makeSUT(expecting: 2)
        sut.apply(makeEvent(makeRequestStarted("s1", "r1"), timestamp: 1_000), at: .seconds(1))
        sut.apply(makeEvent(makeRequestStarted("log", "l1"), source: .log, timestamp: 1_010), at: .seconds(1))
        sut.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: exact(79, 35)), timestamp: 2_000), at: .seconds(2))

        sut.apply(makeEvent(makeRequestCompleted("log", "l2", usage: exact(90, 10)), source: .log, timestamp: 9_000), at: .seconds(9))

        XCTAssertEqual(sut.sessions.map(\.requests.count), [2])
        XCTAssertEqual(sut.finishedRequests, 1)
    }

    func test_finishedRequests_takesTheLogsWordWithoutTheProbe() {
        var sut = makeSUT(expecting: 1)

        sut.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: exact(79, 35)), source: .log), at: .seconds(1))

        XCTAssertEqual(sut.finishedRequests, 1)
    }

    func test_sessions_areInTheOrderTheyStarted() {
        var sut = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("b"), timestamp: 1_000), at: .seconds(1))
        sut.apply(makeEvent(makeSessionStarted("a"), timestamp: 2_000), at: .seconds(2))

        XCTAssertEqual(sut.sessions.map(\.key.session), ["b", "a"])
    }

    // MARK: - Helpers

    private func makeSUT(expecting requests: Int? = nil) -> RunProgress {
        RunProgress(pid: 4242, expectedRequests: requests, captureText: false)
    }
}

extension RunProgress {
    fileprivate mutating func complete(_ request: RequestID, at seconds: Double) {
        apply(makeEvent(makeRequestCompleted("s1", request, usage: exact(79, 35))), at: .seconds(seconds))
    }

    fileprivate mutating func ending(at seconds: Double, appIsRunning: Bool = true) -> Ending? {
        ending(at: .seconds(seconds), appIsRunning: appIsRunning)
    }
}

import XCTest
import BrimCore

final class SessionAggregatorReconciliationTests: XCTestCase {
    func test_apply_linksTheLogSessionToTheProbeSessionHoldingTheSameRequestAndKeepsTheProbes() {
        var sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
        ])

        let changed = sut.apply(makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010))

        XCTAssertEqual(changed, probeKey)
        XCTAssertEqual(sut.session(probeKey)?.key, probeKey)
        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_keepsTheProbeSessionWhenTheLogSessionArrivedFirst() {
        var sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])

        let changed = sut.apply(makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000))

        XCTAssertEqual(changed, probeKey)
        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_sendsLaterRequestsOfEitherSourceToTheMatchingRequestOfTheKeptSession() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
            makeEvent(requestCompleted(probeSession, "7-1-1", total: 100), origin: process, source: .probe, timestamp: 2000),
            makeEvent(requestCompleted(logSession, "LOG-R1", total: 100), origin: process, source: .log, timestamp: 2001),
            makeEvent(requestStarted(logSession, "LOG-R2"), origin: process, source: .log, timestamp: 5000),
            makeEvent(requestStarted(probeSession, "7-1-2"), origin: process, source: .probe, timestamp: 5004),
            makeEvent(requestCompleted(probeSession, "7-1-2", total: 180), origin: process, source: .probe, timestamp: 9000),
        ])

        let session = sut.session(logKey)
        XCTAssertEqual(session?.key, probeKey)
        XCTAssertEqual(session?.requests.map(\.sources), [[.log, .probe], [.log, .probe]])
        XCTAssertEqual(session?.requests.map(\.completedAt), [2000, 9000])
        XCTAssertEqual(session?.requests.map(\.startedAt), [1000, 5000])
    }

    func test_apply_neverLinksSessionsOfAnotherProcess() {
        let otherProcess = Event.Origin(udid: "SIM-A", pid: 8, bundleID: "com.example.App")
        let otherLogKey = Session.Key(processID: otherProcess.processID, session: logSession)
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: otherProcess, source: .log, timestamp: 1010),
        ])

        assertSeparate([probeKey, otherLogKey], in: sut)
    }

    func test_apply_neverLinksRequestsStartingMoreThanTheWindowApart() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1301),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_neverLinksRequestsWithDifferentTotals() {
        let sut = makeAggregator(applying: [
            makeEvent(requestCompleted(probeSession, "7-1-1", total: 128), origin: process, source: .probe, timestamp: 2000),
            makeEvent(requestCompleted(logSession, "LOG-R1", total: 300), origin: process, source: .log, timestamp: 2002),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_neverLinksSessionsWhoseSourcesOverlap() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
            makeEvent(.contextExceeded(.init(tokenCount: 4200)), origin: process, source: .probe, timestamp: 1020),
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_leavesSessionsApartWhenTwoSessionsHoldTheSameRequest() {
        let secondProbeKey = Session.Key(processID: process.processID, session: "7-2")
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(secondProbeKey.session, "7-2-1"), origin: process, source: .probe, timestamp: 1010),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1005),
        ])

        assertSeparate([probeKey, secondProbeKey, logKey], in: sut)
    }

    func test_apply_keepsTheProbeSessionOverOneThatIsNotImplicitAndStartedEarlier() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(.sessionStarted(.init(session: logSession)), origin: process, source: .log, timestamp: 900),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])

        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_withoutAProbeKeepsTheSessionThatIsNotImplicitOverOneThatStartedEarlier() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1000),
            makeEvent(.sessionStarted(.init(session: traceSession)), origin: process, source: .trace, timestamp: 1005),
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1010),
        ])
        XCTAssertEqual(sut.session(logKey)?.key, traceKey)

        let reversed = makeAggregator(applying: [
            makeEvent(.sessionStarted(.init(session: traceSession)), origin: process, source: .trace, timestamp: 1005),
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1010),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1000),
        ])
        XCTAssertEqual(reversed.session(logKey)?.key, traceKey)
    }

    func test_apply_amongImplicitSessionsWithoutAProbeKeepsTheOneThatStartedEarlier() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])

        XCTAssertEqual(sut.session(logKey)?.key, traceKey)
    }

    func test_apply_amongImplicitSessionsStartedTogetherWithoutAProbeKeepsTheOneWhoseKeySortsFirst() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1000),
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1000),
        ])

        XCTAssertLessThan(logKey.description, traceKey.description)
        XCTAssertEqual(sut.session(traceKey)?.key, logKey)
    }

    // MARK: - Helpers

    private func assertSeparate(_ keys: [Session.Key], in sut: SessionAggregator, file: StaticString = #filePath, line: UInt = #line) {
        for key in keys {
            XCTAssertEqual(sut.session(key)?.key, key, "\(key)", file: file, line: line)
        }
    }

    private let process = Event.Origin(udid: "SIM-A", pid: 7, bundleID: "com.example.App")
    private let probeSession: SessionID = "7-1"
    private let logSession: SessionID = "LOG-S1"
    private var probeKey: Session.Key { Session.Key(processID: process.processID, session: probeSession) }
    private var logKey: Session.Key { Session.Key(processID: process.processID, session: logSession) }
    private let traceSession: SessionID = "TRACE-S1"
    private var traceKey: Session.Key { Session.Key(processID: process.processID, session: traceSession) }

    private func requestStarted(_ session: SessionID, _ request: RequestID) -> Event.Payload {
        .requestStarted(.init(session: session, request: request))
    }

    private func requestCompleted(_ session: SessionID, _ request: RequestID, total: Int) -> Event.Payload {
        .requestCompleted(.init(session: session, request: request, usage: .init(total: total, exactness: .exact)))
    }
}

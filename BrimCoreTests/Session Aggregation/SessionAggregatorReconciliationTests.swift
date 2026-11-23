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

    // MARK: - Helpers

    private let process = Event.Origin(udid: "SIM-A", pid: 7, bundleID: "com.example.App")
    private let probeSession: SessionID = "7-1"
    private let logSession: SessionID = "LOG-S1"
    private var probeKey: Session.Key { Session.Key(processID: process.processID, session: probeSession) }
    private var logKey: Session.Key { Session.Key(processID: process.processID, session: logSession) }

    private func requestStarted(_ session: SessionID, _ request: RequestID) -> Event.Payload {
        .requestStarted(.init(session: session, request: request))
    }
}

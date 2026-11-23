import XCTest
import BrimCore

final class SessionAggregatorRemovalTests: XCTestCase {
    func test_removeSessions_deletesTheMatchingSessionsAndKeepsTheOthers() {
        let demoSession = Session.Key(pid: 100, session: "100-1")
        let probeSession = Session.Key(pid: 100, session: "100-2")
        var sut = makeAggregator(applying: [
            makeEvent(.sessionStarted(.init(session: demoSession.session)), origin: Event.Origin(pid: 100), source: .demo, timestamp: 1),
            makeEvent(.sessionStarted(.init(session: probeSession.session)), origin: Event.Origin(pid: 100), source: .probe, timestamp: 2),
        ])

        sut.removeSessions { $0.sources == [.demo] }

        XCTAssertNil(sut.session(demoSession))
        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [probeSession])
    }

    func test_removeSessions_forgetsTheKeysFoldedIntoARemovedSession() {
        var sut = makeAggregator(applying: linkedSessions(in: process) + linkedSessions(in: otherProcess))

        sut.removeSessions { $0.key.processID == process.processID }

        XCTAssertNil(sut.session(logKey(in: process)))
        XCTAssertEqual(sut.mergedKeys(into: logKey(in: process)), [])
        XCTAssertEqual(sut.session(logKey(in: otherProcess))?.key, probeKey(in: otherProcess))
        XCTAssertEqual(sut.mergedKeys(into: probeKey(in: otherProcess)), [logKey(in: otherProcess)])
    }

    func test_removeSessions_letsALaterEventUnderAForgottenKeyStartItsOwnSession() {
        var sut = makeAggregator(applying: linkedSessions(in: process))
        sut.removeSessions { _ in true }

        _ = sut.apply(makeEvent(makeTranscriptMeasured("LOG-S1"), origin: process, source: .log, timestamp: 2000))

        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [logKey(in: process)])
    }

    // MARK: - Helpers

    private let process = Event.Origin(udid: "SIM-A", pid: 7)
    private let otherProcess = Event.Origin(udid: "SIM-A", pid: 8)

    private func linkedSessions(in origin: Event.Origin) -> [Event] {
        [
            makeEvent(makeRequestStarted("PROBE-S1", "PROBE-R1"), origin: origin, source: .probe, timestamp: 1000),
            makeEvent(makeRequestStarted("LOG-S1", "LOG-R1"), origin: origin, source: .log, timestamp: 1010),
        ]
    }

    private func probeKey(in origin: Event.Origin) -> Session.Key {
        Session.Key(processID: origin.processID, session: "PROBE-S1")
    }

    private func logKey(in origin: Event.Origin) -> Session.Key {
        Session.Key(processID: origin.processID, session: "LOG-S1")
    }
}

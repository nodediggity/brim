import BrimCore
import XCTest

final class SessionAggregatorRemovalTests: XCTestCase {
    func test_removeSessions_deletesTheMatchingSessionsAndKeepsTheOthers() {
        let logSession = Session.Key(pid: 100, session: "100-1")
        let probeSession = Session.Key(pid: 100, session: "100-2")
        var sut = makeAggregator(applying: [
            makeEvent(makeSessionStarted(logSession.session), origin: Event.Origin(pid: 100), source: .log, timestamp: 1),
            makeEvent(makeSessionStarted(probeSession.session), origin: Event.Origin(pid: 100), source: .probe, timestamp: 2),
        ])

        sut.removeSessions { $0.sources == [.log] }

        XCTAssertNil(sut.session(logSession))
        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [probeSession])
    }

    func test_removeSessions_forgetsTheKeysFoldedIntoARemovedSession() {
        let removed = makeLinkedSessions(in: process)
        let kept = makeLinkedSessions(in: otherProcess)
        var sut = makeAggregator(applying: removed.events + kept.events)

        sut.removeSessions { $0.key.processID == process.processID }

        XCTAssertNil(sut.session(removed.log))
        XCTAssertEqual(sut.foldedKeys(into: removed.log), [])
        XCTAssertEqual(sut.session(kept.log)?.key, kept.probe)
        XCTAssertEqual(sut.foldedKeys(into: kept.probe), [kept.log])
    }

    func test_removeSessions_letsALaterEventUnderAForgottenKeyStartItsOwnSession() {
        let linked = makeLinkedSessions(in: process)
        var sut = makeAggregator(applying: linked.events)
        sut.removeSessions { _ in true }

        _ = sut.apply(makeEvent(makeTranscriptMeasured(linked.log.session), origin: process, source: .log, timestamp: 2000))

        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [linked.log])
    }

    func test_removeCapturedText_clearsEveryRequestsTextAndChangesNothingElse() {
        let first = Session.Key(pid: 100, session: "100-1")
        let second = Session.Key(pid: 200, session: "200-1")
        let text = Event.RequestText(prompt: "Hi", response: "Hello")
        var sut = makeAggregator(applying: [
            makeEvent(makeRequestCompleted(first.session, "r1", text: text), origin: Event.Origin(pid: 100), timestamp: 10),
            makeEvent(makeRequestCompleted(first.session, "r2"), origin: Event.Origin(pid: 100), timestamp: 20),
            makeEvent(makeRequestCompleted(second.session, "r3", text: text), origin: Event.Origin(pid: 200), timestamp: 30),
        ])
        let keys = sut.sessionsByRecentActivity.map(\.key)
        let expected = sut.sessionsByRecentActivity.map {
            $0.requests.map { request in
                var request = request
                request.text = nil
                return request
            }
        }

        sut.removeCapturedText()

        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), keys)
        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.requests), expected)
        XCTAssertEqual(sut.sessionsByRecentActivity.flatMap(\.requests).map(\.isCompleted), [true, true, true])
    }

    // MARK: - Helpers

    private let process = Event.Origin(udid: "SIM-A", pid: 7)
    private let otherProcess = Event.Origin(udid: "SIM-A", pid: 8)
}

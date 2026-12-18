import BrimCore
import XCTest

final class SessionAggregatorRemovalTests: XCTestCase {
    func test_removeAll_forgetsEverySessionAndTheKeysFoldedIntoThem() {
        let first = makeLinkedSessions(in: process)
        let second = makeLinkedSessions(in: otherProcess)
        var sut = makeAggregator(applying: first.events + second.events)

        sut.removeAll()

        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [])
        XCTAssertNil(sut.session(first.log))
        XCTAssertNil(sut.session(second.log))
        XCTAssertEqual(sut.foldedKeys(into: first.probe), [])
        XCTAssertEqual(sut.foldedKeys(into: second.probe), [])
    }

    func test_removeAll_letsALaterEventUnderAForgottenKeyStartItsOwnSession() {
        let linked = makeLinkedSessions(in: process)
        var sut = makeAggregator(applying: linked.events)
        sut.removeAll()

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

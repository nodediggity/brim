import BrimCore
import XCTest

final class SessionAggregatorNumberingTests: XCTestCase {
    func test_sessionNumbers_numberEachProcessSessionsFromOneInStartOrder() {
        let sut = makeAggregator(applying: [
            start(second, at: 20),
            start(first, at: 10),
            start(otherProcess, at: 5),
        ])

        XCTAssertEqual(sut.sessionNumbers, [first: 1, second: 2, otherProcess: 1])
    }

    func test_sessionNumbers_numberSessionsStartedTogetherByKeyText() {
        let sut = makeAggregator(applying: [
            start(second, at: 10),
            start(first, at: 10),
        ])

        XCTAssertEqual(sut.sessionNumbers, [first: 1, second: 2])
    }

    func test_sessionNumbers_skipASessionFoldedIntoAnother() {
        let linked = makeLinkedSessions(in: Event.Origin(udid: "SIM-A", pid: 7))
        let sut = makeAggregator(applying: linked.events)

        XCTAssertEqual(sut.sessionNumbers, [linked.probe: 1])
    }

    func test_sessionNumbers_areEmptyWithoutSessions() {
        XCTAssertEqual(SessionAggregator().sessionNumbers, [:])
    }

    // MARK: - Helpers

    private let first = Session.Key(pid: 100, session: "100-1")
    private let second = Session.Key(pid: 100, session: "100-2")
    private let otherProcess = Session.Key(pid: 200, session: "200-1")

    private func start(_ key: Session.Key, at timestamp: Double) -> Event {
        makeEvent(makeSessionStarted(key.session), origin: Event.Origin(pid: key.processID.pid), timestamp: timestamp)
    }
}

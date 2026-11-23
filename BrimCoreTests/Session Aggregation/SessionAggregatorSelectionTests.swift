import XCTest
import BrimCore

final class SessionAggregatorSelectionTests: XCTestCase {
    func test_sessionsByRecentActivity_putsTheLatestActivityFirstAcrossProcesses() {
        let sut = makeAggregator(applying: [
            touch(first, at: 10),
            touch(second, at: 30),
            touch(otherProcess, at: 20),
        ])

        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [second, otherProcess, first])
        XCTAssertEqual(sut.mostRecentlyActive?.key, second)
    }

    func test_sessionsByRecentActivity_onATiePutsTheSessionWhoseLatestActivityArrivedLastFirst() {
        var sut = makeAggregator(applying: [
            touch(second, at: 20),
            touch(first, at: 20),
        ])
        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [first, second])

        _ = sut.apply(touch(second, at: 10))
        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [first, second], "a late event does not count")

        _ = sut.apply(touch(second, at: 20))
        XCTAssertEqual(sut.sessionsByRecentActivity.map(\.key), [second, first])
        XCTAssertEqual(sut.mostRecentlyActive?.key, second)
    }

    func test_mostRecentlyActive_isNoneWithoutSessions() {
        XCTAssertNil(SessionAggregator().mostRecentlyActive)
        XCTAssertEqual(SessionAggregator().sessionsByRecentActivity, [])
    }

    // MARK: - Helpers

    private let first = Session.Key(pid: 100, session: "100-1")
    private let second = Session.Key(pid: 100, session: "100-2")
    private let otherProcess = Session.Key(pid: 200, session: "200-1")

    private func touch(_ key: Session.Key, at timestamp: Double) -> Event {
        makeEvent(makeTranscriptMeasured(key.session), origin: Event.Origin(udid: key.processID.udid, pid: key.processID.pid), timestamp: timestamp)
    }
}

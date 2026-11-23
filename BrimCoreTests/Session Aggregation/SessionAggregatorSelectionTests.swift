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

    func test_activeSessions_areTheSessionsNotEndedAndActiveWithinTenMinutesInRecentActivityOrder() {
        let sut = makeAggregator(applying: [
            touch(first, at: 1_000),
            touch(otherProcess, at: 2_000),
            touch(second, at: 3_000),
            end(second, at: 3_000),
        ])

        XCTAssertEqual(SessionAggregator.idleTimeoutMs, 600_000)
        XCTAssertEqual(sut.activeSessions(now: 3_000).map(\.key), [otherProcess, first])
        XCTAssertEqual(sut.activeSessions(now: 601_000).map(\.key), [otherProcess, first], "exactly ten minutes")
        XCTAssertEqual(sut.activeSessions(now: 601_001).map(\.key), [otherProcess])
        XCTAssertEqual(sut.activeSessions(now: 602_001).map(\.key), [])
    }

    func test_activeSessions_useTheCallersIdleTimeout() {
        let sut = makeAggregator(applying: [touch(first, at: 1_000)])

        XCTAssertEqual(sut.activeSessions(now: 1_500, idleTimeout: 500).map(\.key), [first])
        XCTAssertEqual(sut.activeSessions(now: 1_501, idleTimeout: 500).map(\.key), [])
    }

    func test_shownSessions_withNoneActiveLingerOnTheMostRecentlyActiveSessionForUnderEightSecondsAfterItEnded() {
        let sut = makeAggregator(applying: [
            touch(first, at: 500),
            end(first, at: 1_000),
        ])

        XCTAssertEqual(SessionAggregator.endedLingerMs, 8_000)
        XCTAssertEqual(sut.activeSessions(now: 2_000).map(\.key), [])
        XCTAssertEqual(sut.shownSessions(now: 2_000).map(\.key), [first])
        XCTAssertEqual(sut.shownSessions(now: 8_999).map(\.key), [first])
        XCTAssertEqual(sut.shownSessions(now: 9_000).map(\.key), [], "exactly eight seconds")
    }

    func test_shownSessions_areTheActiveSessionsWhenAnyIsActive() {
        let sut = makeAggregator(applying: [
            touch(first, at: 500),
            end(first, at: 1_000),
            touch(second, at: 3_000),
        ])

        XCTAssertEqual(sut.shownSessions(now: 3_000).map(\.key), [second])
    }

    func test_shownSessions_neverLingerOnAnEndedSessionWhileAnotherIsActive() {
        let sut = makeAggregator(applying: [
            touch(first, at: 500),
            touch(second, at: 600),
            end(second, at: 1_000),
        ])

        XCTAssertEqual(sut.shownSessions(now: 2_000).map(\.key), [first])
    }

    func test_shownSessions_measureTheLingerFromTheEndSoALaterEventDoesNotRestartIt() {
        let sut = makeAggregator(applying: [
            end(first, at: 1_000),
            touch(first, at: 5_000),
        ])

        XCTAssertEqual(sut.shownSessions(now: 8_999).map(\.key), [first])
        XCTAssertEqual(sut.shownSessions(now: 9_000).map(\.key), [])
    }

    func test_shownSessions_neverLingerOnASessionThatWentIdleWithoutEnding() {
        let sut = makeAggregator(applying: [touch(first, at: 1_000)])

        XCTAssertEqual(sut.shownSessions(now: 1_600, idleTimeout: 500).map(\.key), [])
    }

    func test_shownSessions_useTheCallersIdleTimeoutAndLinger() {
        let sut = makeAggregator(applying: [
            touch(first, at: 500),
            touch(second, at: 600),
            end(second, at: 1_000),
        ])

        XCTAssertEqual(sut.shownSessions(now: 1_100, idleTimeout: 500, linger: 200).map(\.key), [second])
        XCTAssertEqual(sut.shownSessions(now: 1_200, idleTimeout: 500, linger: 200).map(\.key), [])
    }

    // MARK: - Helpers

    private let first = Session.Key(pid: 100, session: "100-1")
    private let second = Session.Key(pid: 100, session: "100-2")
    private let otherProcess = Session.Key(pid: 200, session: "200-1")

    private func end(_ key: Session.Key, at timestamp: Double) -> Event {
        makeEvent(.sessionEnded(.init(session: key.session)), origin: origin(of: key), timestamp: timestamp)
    }

    private func touch(_ key: Session.Key, at timestamp: Double) -> Event {
        makeEvent(makeTranscriptMeasured(key.session), origin: origin(of: key), timestamp: timestamp)
    }

    private func origin(of key: Session.Key) -> Event.Origin {
        Event.Origin(udid: key.processID.udid, pid: key.processID.pid)
    }
}

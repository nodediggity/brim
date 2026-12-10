import XCTest
import BrimCore

final class ExportedEventsTests: XCTestCase {
    func test_readFrom_isAMinuteBeforeTheSessionStarted() {
        XCTAssertEqual(ExportedEvents.readFrom(for: makeSession()), 40_000)
    }

    func test_chosen_takesTheSessionsEventsOfItsProcessOnly() {
        let own = event(makeSessionStarted("s1"), at: 100_000)
        let otherSession = event(makeSessionStarted("s2"), at: 100_001)
        let otherPid = event(makeSessionStarted("s1"), origin: Event.Origin(udid: "SIM", pid: 8), at: 100_002)
        let otherSimulator = event(makeSessionStarted("s1"), origin: Event.Origin(udid: "OTHER", pid: 7), at: 100_003)
        let onTheMac = event(makeSessionStarted("s1"), origin: Event.Origin(pid: 7), at: 100_004)

        XCTAssertEqual(chosen(from: [own, otherSession, otherPid, otherSimulator, onTheMac]), [own])
    }

    func test_chosen_takesTheEventsOfSessionsFoldedIntoIt() {
        let own = event(makeRequestStarted("s1", "r1"), at: 100_000)
        let folded = event(makeRequestStarted("log-s1", "r1"), source: .log, at: 100_001)

        XCTAssertEqual(chosen(from: [own, folded], foldedKeys: [Session.Key(udid: "SIM", pid: 7, session: "log-s1")]), [own, folded])
    }

    func test_chosen_takesEveryProbeStatusOfTheProcessWheneverItCame() {
        let before = event(.probeStatus(.init(state: .loaded)), at: 1)
        let long = event(.probeStatus(.init(state: .hooked)), at: 9_000_000)
        let otherPid = event(.probeStatus(.init(state: .loaded)), origin: Event.Origin(udid: "SIM", pid: 8), at: 100_000)

        XCTAssertEqual(chosen(from: [before, long, otherPid]), [before, long])
    }

    func test_chosen_takesAnOverflowWithoutASessionFromTheStartToASecondAfterTheLastActivity() {
        let early = event(.contextExceeded(.init()), at: 99_999)
        let atStart = event(.contextExceeded(.init()), at: 100_000)
        let atLimit = event(.contextExceeded(.init()), at: 201_000)
        let late = event(.contextExceeded(.init()), at: 201_001)
        let otherPid = event(.contextExceeded(.init()), origin: Event.Origin(udid: "SIM", pid: 8), at: 150_000)

        XCTAssertEqual(chosen(from: [early, atStart, atLimit, late, otherPid]), [atStart, atLimit])
    }

    func test_chosen_endsTheOverflowWindowASecondAfterTheEndOnceEnded() {
        let atLimit = event(.contextExceeded(.init()), at: 151_000)
        let late = event(.contextExceeded(.init()), at: 151_001)

        XCTAssertEqual(chosen(from: [atLimit, late], session: makeSession(endedAt: 150_000)), [atLimit])
    }

    func test_chosen_leavesOutAnOverflowOfAnotherSession() {
        let other = event(.contextExceeded(.init(session: "s2")), at: 150_000)

        XCTAssertEqual(chosen(from: [other]), [])
    }

    func test_chosen_ordersByTimestampKeepingTheStoredOrderOfTies() {
        let third = event(makeRequestStarted("s1", "r2"), at: 300_000)
        let first = event(makeSessionStarted("s1"), at: 100_000)
        let secondA = event(makeRequestStarted("s1", "r1"), at: 200_000)
        let secondB = event(makeRequestCompleted("s1", "r1"), at: 200_000)

        XCTAssertEqual(chosen(from: [third, secondB, first, secondA]), [first, secondB, secondA, third])
    }

    // MARK: - Helpers

    private func makeSession(endedAt: Double? = nil) -> Session {
        Session(key: Session.Key(udid: "SIM", pid: 7, session: "s1"), isImplicit: false, startedAt: 100_000, lastActivity: 200_000, endedAt: endedAt)
    }

    private func chosen(from stored: [Event], session: Session? = nil, foldedKeys: [Session.Key] = []) -> [Event] {
        ExportedEvents.chosen(for: session ?? makeSession(), foldedKeys: foldedKeys, from: stored)
    }

    private func event(_ payload: Event.Payload, origin: Event.Origin = Event.Origin(udid: "SIM", pid: 7), source: Event.SourceKind = .probe, at timestamp: Double) -> Event {
        makeEvent(payload, origin: origin, source: source, timestamp: timestamp)
    }
}

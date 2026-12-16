import BrimCore
import XCTest

final class PopoverContentChangeTests: XCTestCase {
    func test_change_toEndedOrASession_isNavigatingDeeper() {
        XCTAssertEqual(PopoverContentChange(from: live(), to: ended()), .navigated(deeper: true))
        XCTAssertEqual(PopoverContentChange(from: live(), to: session()), .navigated(deeper: true))
        XCTAssertEqual(PopoverContentChange(from: ended(), to: session()), .navigated(deeper: true))
    }

    func test_change_backFromASessionOrEnded_isNavigatingBack() {
        XCTAssertEqual(PopoverContentChange(from: session(), to: live()), .navigated(deeper: false))
        XCTAssertEqual(PopoverContentChange(from: session(), to: ended()), .navigated(deeper: false))
        XCTAssertEqual(PopoverContentChange(from: ended(), to: live()), .navigated(deeper: false))
    }

    func test_change_ofTheLiveScreenBetweenEmptyAndOverview_isAChangeOfForm() {
        XCTAssertEqual(PopoverContentChange(from: live(), to: live(sessions: 1)), .reformed)
        XCTAssertEqual(PopoverContentChange(from: live(sessions: 2), to: live()), .reformed)
    }

    func test_change_withinTheSameScreenAndForm_isAnUpdate() {
        XCTAssertEqual(PopoverContentChange(from: live(), to: live(endedToday: 1)), .updated)
        XCTAssertEqual(PopoverContentChange(from: live(sessions: 1), to: live(sessions: 2)), .updated)
        XCTAssertEqual(PopoverContentChange(from: ended(), to: ended(sessions: 1)), .updated)
        XCTAssertEqual(PopoverContentChange(from: session("s1"), to: session("s2")), .updated)
    }

    // MARK: - Helpers

    private func live(sessions count: Int = 0, endedToday: Int = 0) -> PopoverContentViewModel {
        let sessions = makeSessions(count)
        return map(.live(sessions.isEmpty ? .empty : .overview(sessions), endedToday: endedToday), sessions)
    }

    private func ended(sessions count: Int = 0) -> PopoverContentViewModel {
        let sessions = makeSessions(count)
        return map(.ended(sessions), sessions)
    }

    private func session(_ id: SessionID = "s1") -> PopoverContentViewModel {
        let session = makeSession(id, pid: 4242)
        return map(.session(session, back: .live), [session])
    }

    private func map(_ screen: PopoverScreen, _ sessions: [Session]) -> PopoverContentViewModel {
        let groups = sessions.isEmpty ? [] : [SimulatorGroup(udid: nil, apps: sessions.map { AppGroup(processID: $0.key.processID, sessions: [$0]) })]
        let inputs = PopoverInputs(
            numbers: Dictionary(uniqueKeysWithValues: sessions.map { ($0.key, 1) }), names: [:], simulators: [],
            host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available), budget: .default, now: 1_800_000_000_000,
            locale: Locale(identifier: "en_US"), calendar: Calendar(identifier: .gregorian))
        return PopoverContentPresenter.map(screen: screen, groups: groups, inputs: inputs)
    }

    private func makeSessions(_ count: Int) -> [Session] {
        (0..<count).map { makeSession(SessionID(rawValue: "s\($0)"), pid: 4242 + $0) }
    }

    private func makeSession(_ id: SessionID, pid: Int) -> Session {
        var aggregator = SessionAggregator()
        _ = aggregator.apply(makeEvent(makeSessionStarted(id), origin: Event.Origin(pid: pid, process: "Notes")))
        return aggregator.sessionsByRecentActivity[0]
    }
}

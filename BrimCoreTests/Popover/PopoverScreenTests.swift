import BrimCore
import XCTest

final class PopoverScreenTests: XCTestCase {
    func test_init_withoutSessionsIsTheEmptyLiveScreen() {
        let sut = makeScreen(SessionAggregator())

        XCTAssertEqual(sut, .live(.empty, endedToday: 0))
    }

    func test_init_withOneShownSessionListsIt() {
        let aggregator = makeAggregator(started: ["s1"])

        let sut = makeScreen(aggregator)

        XCTAssertEqual(sut, .live(.overview([session("s1", in: aggregator)]), endedToday: 0))
    }

    func test_init_keepsAJustEndedSessionListedWhileItLingersWithoutCountingItAsEnded() {
        var aggregator = makeAggregator(started: ["s1"])
        _ = aggregator.apply(makeEvent(.sessionEnded(.init(session: "s1")), timestamp: nowMs - 1_000))

        XCTAssertEqual(makeScreen(aggregator), .live(.overview([session("s1", in: aggregator)]), endedToday: 0))
        XCTAssertEqual(makeScreen(aggregator, showingEnded: true), .ended([]))
    }

    func test_init_countsAJustEndedSessionOnceItStopsLingering() {
        var aggregator = makeAggregator(started: ["s1"])
        _ = aggregator.apply(makeEvent(.sessionEnded(.init(session: "s1")), timestamp: nowMs - 8_000))

        XCTAssertEqual(makeScreen(aggregator), .live(.empty, endedToday: 1))
    }

    func test_init_withSeveralShownSessionsIsTheOverviewInRecentActivityOrder() {
        let aggregator = makeAggregator(started: ["s1", "s2"])

        let sut = makeScreen(aggregator)

        XCTAssertEqual(sut, .live(.overview([session("s2", in: aggregator), session("s1", in: aggregator)]), endedToday: 0))
    }

    func test_init_countsTheSessionsThatEndedOrWentIdleSinceTheStartOfTheDay() {
        var aggregator = SessionAggregator()
        _ = aggregator.apply(makeEvent(makeSessionStarted("before midnight"), timestamp: startOfDayMs - 1))
        _ = aggregator.apply(makeEvent(makeSessionStarted("idle"), timestamp: startOfDayMs))
        _ = aggregator.apply(makeEvent(makeSessionStarted("ended"), timestamp: nowMs - 60_000))
        _ = aggregator.apply(makeEvent(.sessionEnded(.init(session: "ended")), timestamp: nowMs - 30_000))
        _ = aggregator.apply(makeEvent(makeSessionStarted("active"), timestamp: nowMs))

        let sut = makeScreen(aggregator)

        XCTAssertEqual(sut, .live(.overview([session("active", in: aggregator)]), endedToday: 2))
    }

    func test_init_whileShowingEndedSessionsListsTodaysInRecentActivityOrder() {
        var aggregator = SessionAggregator()
        _ = aggregator.apply(makeEvent(makeSessionStarted("idle"), timestamp: startOfDayMs))
        _ = aggregator.apply(makeEvent(makeSessionStarted("ended"), timestamp: nowMs - 60_000))
        _ = aggregator.apply(makeEvent(.sessionEnded(.init(session: "ended")), timestamp: nowMs - 30_000))
        _ = aggregator.apply(makeEvent(makeSessionStarted("active"), timestamp: nowMs))

        let sut = makeScreen(aggregator, showingEnded: true)

        XCTAssertEqual(sut, .ended([session("ended", in: aggregator), session("idle", in: aggregator)]))
    }

    func test_init_withASelectedSessionShowsItWithTheWayBack() {
        let aggregator = makeAggregator(started: ["s1", "s2"])
        let selected = session("s1", in: aggregator)

        XCTAssertEqual(makeScreen(aggregator, selected: selected.key), .session(selected, back: .live))
        XCTAssertEqual(makeScreen(aggregator, selected: selected.key, showingEnded: true), .session(selected, back: .ended))
    }

    func test_init_ignoresASelectionWhoseSessionHasGone() {
        let aggregator = makeAggregator(started: ["s1"])
        let gone = Session.Key(processID: ProcessID(udid: nil, pid: 1), session: "gone")

        XCTAssertEqual(makeScreen(aggregator, selected: gone), .live(.overview([session("s1", in: aggregator)]), endedToday: 0))
        XCTAssertEqual(makeScreen(aggregator, selected: gone, showingEnded: true), .ended([]))
    }

    func test_sessions_areEveryShownSession() {
        let aggregator = makeAggregator(started: ["s1", "s2"])
        let (s1, s2) = (session("s1", in: aggregator), session("s2", in: aggregator))

        XCTAssertEqual(PopoverScreen.live(.empty, endedToday: 1).sessions, [])
        XCTAssertEqual(PopoverScreen.live(.overview([s2, s1]), endedToday: 0).sessions, [s2, s1])
        XCTAssertEqual(PopoverScreen.ended([s1]).sessions, [s1])
        XCTAssertEqual(PopoverScreen.session(s2, back: .live).sessions, [s2])
    }

    func test_init_withASelectedSessionDoesntReadTheSessions() {
        let aggregator = makeAggregator(started: ["s1"])
        let selected = session("s1", in: aggregator)
        var read = 0
        func sessions() -> [Session] {
            read += 1
            return aggregator.sessionsByRecentActivity
        }

        _ = PopoverScreen(sessions: sessions(), selected: selected, showingEnded: false, now: nowMs, startOfDay: startOfDayMs)
        XCTAssertEqual(read, 0)

        _ = PopoverScreen(sessions: sessions(), selected: nil, showingEnded: false, now: nowMs, startOfDay: startOfDayMs)
        XCTAssertEqual(read, 1)
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private var startOfDayMs: Double { nowMs - 8 * 3_600_000 }

    private func makeScreen(_ aggregator: SessionAggregator, selected: Session.Key? = nil, showingEnded: Bool = false) -> PopoverScreen {
        PopoverScreen(
            sessions: aggregator.sessionsByRecentActivity, selected: selected.flatMap(aggregator.session), showingEnded: showingEnded, now: nowMs,
            startOfDay: startOfDayMs)
    }

    /// Sessions started a second apart, the last one latest.
    private func makeAggregator(started sessions: [SessionID]) -> SessionAggregator {
        var aggregator = SessionAggregator()
        for (index, session) in sessions.enumerated() {
            _ = aggregator.apply(makeEvent(makeSessionStarted(session), timestamp: nowMs - Double(sessions.count - index) * 1_000))
        }
        return aggregator
    }

    private func session(_ id: SessionID, in aggregator: SessionAggregator) -> Session {
        aggregator.sessionsByRecentActivity.first { $0.key.session == id }!
    }
}

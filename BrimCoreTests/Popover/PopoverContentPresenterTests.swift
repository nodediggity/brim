import BrimCore
import XCTest

final class PopoverContentPresenterTests: XCTestCase {
    func test_map_showsTheEmptyStatesCardsWithoutAnEndedRowWhenNothingEndedToday() {
        let sut = map(.live(.empty, endedToday: 0))

        XCTAssertEqual(sut, .live(.empty(EmptyStatePresenter.map(host: host, simulators: [], locale: locale)), endedToday: nil))
    }

    func test_map_showsTheSessionInFocusAndTheEndedRow() {
        let notes = makeSession("s1", process: "Notes")

        let sut = map(.live(.focus(notes), endedToday: 1), numbers: [notes.key: 2])

        XCTAssertEqual(sut, .live(.focus(FocusPresenter.map(session: notes, context: context(numbers: [notes.key: 2]))), endedToday: EndedTodayRowViewModel(
            title: "Ended today", count: "1 session", accessibilityLabel: "Ended today, 1 session", accessibilityHint: "Lists today's ended sessions")))
    }

    func test_map_listsTheShownSessionsInTheirOrder() {
        let notes = makeSession("s1", process: "Notes")
        let mail = makeSession("s2", process: "Mail")

        let sut = map(.live(.overview([mail, notes]), endedToday: 3), numbers: [notes.key: 1, mail.key: 1])

        guard case let .live(.overview(rows), endedToday) = sut else { return XCTFail("Got \(sut)") }
        XCTAssertEqual(rows.map(\.title), ["Mail · session 1", "Notes · session 1"])
        XCTAssertEqual(endedToday?.count, "3 sessions")
        XCTAssertEqual(endedToday?.accessibilityLabel, "Ended today, 3 sessions")
    }

    func test_map_listsTodaysEndedSessionsWithTheWayBackToTheActiveOnes() {
        let notes = makeSession("s1", process: "Notes")

        XCTAssertEqual(map(.ended([notes]), numbers: [notes.key: 1]), .ended(back: "Active sessions", sessions: [SessionRowViewModel(key: notes.key, title: "Notes · session 1")], emptyText: nil))
        XCTAssertEqual(map(.ended([])), .ended(back: "Active sessions", sessions: [], emptyText: "No sessions"))
    }

    func test_map_showsASelectedSessionInFocusWithTheWayBackToWhereItWasOpened() {
        let notes = makeSession("s1", process: "Notes")
        let focus = FocusPresenter.map(session: notes, context: context(numbers: [notes.key: 1]))

        XCTAssertEqual(map(.session(notes, back: .live), numbers: [notes.key: 1]), .session(back: "All sessions", session: focus))
        XCTAssertEqual(map(.session(notes, back: .ended), numbers: [notes.key: 1]), .session(back: "Ended today", session: focus))
    }

    func test_map_namesAListedSessionWithoutANumberByItsAppAlone() {
        let notes = makeSession("s1", process: "Notes")

        XCTAssertEqual(map(.ended([notes])), .ended(back: "Active sessions", sessions: [SessionRowViewModel(key: notes.key, title: "Notes")], emptyText: nil))
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")
    private let host = HostModel(majorVersion: 27, minorVersion: 1, availability: .available)

    private func map(_ screen: PopoverScreen, numbers: [Session.Key: Int] = [:]) -> PopoverContentViewModel {
        PopoverContentPresenter.map(screen: screen, context: context(numbers: numbers))
    }

    private func context(numbers: [Session.Key: Int]) -> PopoverContext {
        PopoverContext(
            numbers: numbers, names: [:], simulators: [], host: host, budget: .default, now: 1_800_000_000_000, locale: locale,
            calendar: Calendar(identifier: .gregorian))
    }

    private func makeSession(_ id: SessionID, process: String) -> Session {
        var aggregator = SessionAggregator()
        _ = aggregator.apply(makeEvent(makeSessionStarted(id), origin: Event.Origin(pid: 4242, process: process)))
        return aggregator.sessionsByRecentActivity[0]
    }
}

import BrimCore
import XCTest

final class PopoverContentPresenterTests: XCTestCase {
    func test_map_showsTheEmptyStatesCardsWithoutAnEndedRowWhenNothingEndedToday() {
        let sut = map(.live(.empty, endedToday: 0))

        XCTAssertEqual(sut, .live(.empty(EmptyStatePresenter.map(host: host, simulators: [], locale: locale)), endedToday: nil))
    }

    func test_map_listsASingleShownSessionWithTheEndedRow() {
        let notes = makeSession("s1", process: "Notes")
        let groups = [SimulatorGroup(udid: nil, apps: [AppGroup(processID: notes.key.processID, sessions: [notes])])]

        let sut = map(.live(.overview([notes]), endedToday: 1), groups: groups, numbers: [notes.key: 2])

        XCTAssertEqual(sut, .live(
            .overview(SessionListPresenter.overview(sessions: [notes], groups: groups, context: context(numbers: [notes.key: 2]))),
            endedToday: EndedTodayRowViewModel(
            title: "Ended today", count: "1 session", accessibilityLabel: "Ended today, 1 session", accessibilityHint: "Lists today's ended sessions")))
    }

    func test_map_showsTheOverviewOfTheShownSessionsInTheirGroups() {
        let notes = makeSession("s1", process: "Notes")
        let mail = makeSession("s2", process: "Mail", pid: 4343)
        let groups = [SimulatorGroup(udid: nil, apps: [
            AppGroup(processID: mail.key.processID, sessions: [mail]), AppGroup(processID: notes.key.processID, sessions: [notes]),
        ])]
        let numbers = [notes.key: 1, mail.key: 1]

        let sut = map(.live(.overview([mail, notes]), endedToday: 3), groups: groups, numbers: numbers)

        XCTAssertEqual(sut, .live(
            .overview(SessionListPresenter.overview(sessions: [mail, notes], groups: groups, context: context(numbers: numbers))),
            endedToday: EndedTodayRowViewModel(
                title: "Ended today", count: "3 sessions", accessibilityLabel: "Ended today, 3 sessions",
                accessibilityHint: "Lists today's ended sessions")))
    }

    func test_map_listsTodaysEndedSessionsInTheirGroupsWithTheWayBackToTheActiveOnes() {
        let notes = makeSession("s1", process: "Notes")
        let groups = [SimulatorGroup(udid: nil, apps: [AppGroup(processID: notes.key.processID, sessions: [notes])])]

        XCTAssertEqual(map(.ended([notes]), groups: groups, numbers: [notes.key: 1]), .ended(
            back: "Active sessions",
            groups: SessionListPresenter.ended(sessions: [notes], groups: groups, context: context(numbers: [notes.key: 1])), emptyText: nil))
        XCTAssertEqual(map(.ended([])), .ended(back: "Active sessions", groups: [], emptyText: "No sessions"))
    }

    func test_map_showsASelectedSessionInFocusWithTheWayBackToWhereItWasOpened() {
        let notes = makeSession("s1", process: "Notes")
        let focus = FocusPresenter.map(session: notes, context: context(numbers: [notes.key: 1]))

        XCTAssertEqual(map(.session(notes, back: .live), numbers: [notes.key: 1]), .session(back: "All sessions", session: focus))
        XCTAssertEqual(map(.session(notes, back: .ended), numbers: [notes.key: 1]), .session(back: "Ended today", session: focus))
    }

    func test_map_worksOutTheGroupsOnlyForAList() {
        let notes = makeSession("s1", process: "Notes")
        var asked = 0
        func groups() -> [SimulatorGroup] {
            asked += 1
            return []
        }

        _ = PopoverContentPresenter.map(screen: .session(notes, back: .live), groups: groups(), context: context(numbers: [:]))
        _ = PopoverContentPresenter.map(screen: .live(.empty, endedToday: 0), groups: groups(), context: context(numbers: [:]))
        XCTAssertEqual(asked, 0)

        _ = PopoverContentPresenter.map(screen: .ended([notes]), groups: groups(), context: context(numbers: [:]))
        XCTAssertEqual(asked, 1)
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")
    private let host = HostModel(majorVersion: 27, minorVersion: 1, availability: .available)

    private func map(_ screen: PopoverScreen, groups: [SimulatorGroup] = [], numbers: [Session.Key: Int] = [:]) -> PopoverContentViewModel {
        PopoverContentPresenter.map(screen: screen, groups: groups, context: context(numbers: numbers))
    }

    private func context(numbers: [Session.Key: Int]) -> PopoverContext {
        PopoverContext(
            numbers: numbers, names: [:], simulators: [], host: host, budget: .default, now: 1_800_000_000_000, locale: locale,
            calendar: Calendar(identifier: .gregorian))
    }

    private func makeSession(_ id: SessionID, process: String, pid: Int = 4242) -> Session {
        var aggregator = SessionAggregator()
        _ = aggregator.apply(makeEvent(makeSessionStarted(id), origin: Event.Origin(pid: pid, process: process)))
        return aggregator.sessionsByRecentActivity[0]
    }
}

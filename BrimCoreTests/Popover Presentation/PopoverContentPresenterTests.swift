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

        XCTAssertEqual(
            sut,
            .live(
                .overview(SessionListPresenter.overview(sessions: [notes], groups: groups, inputs: inputs(numbers: [notes.key: 2]))),
                endedToday: EndedTodayRowViewModel(
                    title: "Ended today", count: "1 session", accessibilityLabel: "Ended today, 1 session",
                    accessibilityHint: "Lists today's ended sessions")))
    }

    func test_map_showsTheOverviewOfTheShownSessionsInTheirGroups() {
        let notes = makeSession("s1", process: "Notes")
        let mail = makeSession("s2", process: "Mail", pid: 4343)
        let groups = [
            SimulatorGroup(
                udid: nil,
                apps: [
                    AppGroup(processID: mail.key.processID, sessions: [mail]), AppGroup(processID: notes.key.processID, sessions: [notes]),
                ])
        ]
        let numbers = [notes.key: 1, mail.key: 1]

        let sut = map(.live(.overview([mail, notes]), endedToday: 3), groups: groups, numbers: numbers)

        XCTAssertEqual(
            sut,
            .live(
                .overview(SessionListPresenter.overview(sessions: [mail, notes], groups: groups, inputs: inputs(numbers: numbers))),
                endedToday: EndedTodayRowViewModel(
                    title: "Ended today", count: "3 sessions", accessibilityLabel: "Ended today, 3 sessions",
                    accessibilityHint: "Lists today's ended sessions")))
    }

    func test_map_listsTodaysEndedSessionsInTheirGroupsWithTheWayBackToTheActiveOnes() {
        let notes = makeSession("s1", process: "Notes")
        let groups = [SimulatorGroup(udid: nil, apps: [AppGroup(processID: notes.key.processID, sessions: [notes])])]

        XCTAssertEqual(
            map(.ended([notes]), groups: groups, numbers: [notes.key: 1]),
            .ended(
                back: "Active sessions",
                groups: SessionListPresenter.ended(sessions: [notes], groups: groups, inputs: inputs(numbers: [notes.key: 1])), emptyText: nil))
        XCTAssertEqual(map(.ended([])), .ended(back: "Active sessions", groups: [], emptyText: "No sessions"))
    }

    func test_map_showsASelectedSessionInFocusWithTheWayBackToWhereItWasOpened() {
        let notes = makeSession("s1", process: "Notes")
        let focus = FocusPresenter.map(session: notes, inputs: inputs(numbers: [notes.key: 1]))

        XCTAssertEqual(map(.session(notes, back: .live), numbers: [notes.key: 1]), .session(back: "All sessions", session: focus))
        XCTAssertEqual(map(.session(notes, back: .ended), numbers: [notes.key: 1]), .session(back: "Ended today", session: focus))
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")
    private let host = HostModel(majorVersion: 27, minorVersion: 1, availability: .available)

    func test_announcements_tellOfARelaunchFailingWhenItsLineAppears() {
        let failed = PopoverContentViewModel.ended(back: "Active sessions", groups: [group(failure: "Relaunch failed: x")], emptyText: nil)
        let none = PopoverContentViewModel.ended(back: "Active sessions", groups: [group(failure: nil)], emptyText: nil)
        let overview = PopoverContentViewModel.live(
            .overview(OverviewViewModel(tiles: [], groups: [group(failure: "Relaunch failed: x")])), endedToday: nil)

        XCTAssertEqual(failed.announcements(since: none), ["Relaunch failed: x"])
        XCTAssertEqual(overview.announcements(since: none), ["Relaunch failed: x"])
        XCTAssertEqual(failed.announcements(since: failed), [])
        XCTAssertEqual(failed.announcements(since: overview), [])
        XCTAssertEqual(none.announcements(since: failed), [])
        XCTAssertEqual(failed.announcements(since: nil), [])
    }

    func test_announcements_tellOfARelaunchFailingFromTheSessionScreen() {
        let session = makeSession(SessionID("7-1"), process: "App")
        let failed = focus(session, relaunches: AppRelaunches(states: [session.key.processID: .failed(ProbeLauncher.Failure.probeMissing)]))
        let ready = focus(session, relaunches: AppRelaunches())

        XCTAssertEqual(failed.announcements(since: ready), ["Relaunch failed: libBrimProbe.dylib isn't in Brim's bundle"])
        XCTAssertEqual(failed.announcements(since: failed), [])
        XCTAssertEqual(ready.announcements(since: failed), [])
    }

    private func focus(_ session: Session, relaunches: AppRelaunches) -> PopoverContentViewModel {
        let inputs = PopoverInputs(
            numbers: [:], names: [:], simulators: [], host: host, budget: .default, now: 1_800_000_000_000, locale: locale,
            calendar: Calendar(identifier: .gregorian), relaunches: relaunches)
        return .session(
            back: "All sessions",
            session: FocusViewModel(session: SessionCardPresenter.map(session: session, inputs: inputs), outlook: nil, requests: nil))
    }

    private func group(failure: String?) -> SimulatorGroupViewModel {
        let relaunch = AppRelaunchViewModel(
            target: AppRelaunchTarget(process: ProcessID(udid: "u", pid: 1), bundleID: nil), state: .available,
            accessibilityLabel: "Relaunch with Probe",
            toolTip: nil, failure: failure, dismissTitle: "Dismiss")
        return SimulatorGroupViewModel(
            id: "u", isHost: false, title: "iPhone", state: nil, toolTip: "u", notes: [],
            apps: [
                AppCardViewModel(id: "app", appName: "App", avatar: AvatarViewModel(initials: "A", colorIndex: 0), relaunch: relaunch, sessions: [])
            ])
    }

    private func map(_ screen: PopoverScreen, groups: [SimulatorGroup] = [], numbers: [Session.Key: Int] = [:]) -> PopoverContentViewModel {
        PopoverContentPresenter.map(screen: screen, groups: groups, inputs: inputs(numbers: numbers))
    }

    private func inputs(numbers: [Session.Key: Int]) -> PopoverInputs {
        PopoverInputs(
            numbers: numbers, names: [:], simulators: [], host: host, budget: .default, now: 1_800_000_000_000, locale: locale,
            calendar: Calendar(identifier: .gregorian))
    }

    private func makeSession(_ id: SessionID, process: String, pid: Int = 4242) -> Session {
        var aggregator = SessionAggregator()
        _ = aggregator.apply(makeEvent(makeSessionStarted(id), origin: Event.Origin(pid: pid, process: process)))
        return aggregator.sessionsByRecentActivity[0]
    }
}

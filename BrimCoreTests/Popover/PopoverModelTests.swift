import BrimCore
import Foundation
import XCTest

@MainActor
final class PopoverModelTests: XCTestCase {
    func test_select_showsTheSessionAndGoingBackReturnsToLive() {
        let (sut, tracker, _, _) = makeSUT()
        tracker.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        tracker.apply(makeEvent(makeSessionStarted("s2"), timestamp: nowMs))
        let selected = tracker.aggregator.sessionsByRecentActivity[1]

        sut.select(selected.key)
        XCTAssertEqual(sut.screen, .session(selected, back: .live))
        sut.goBack()

        XCTAssertNil(sut.navigation.selectedSession)
        guard case .live(.overview, _) = sut.screen else { return XCTFail("Got \(sut.screen)") }
    }

    func test_open_showsTheSessionAndTellsOfTheChange() {
        let (sut, tracker, _, changes) = makeSUT()
        let key = start("s1", in: tracker)

        XCTAssertTrue(sut.open(key))

        XCTAssertEqual(sut.screen, .session(tracker.aggregator.session(key)!, back: .live))
        XCTAssertEqual(changes.count, 1)
    }

    func test_open_aFoldedCopyShowsTheSessionItWasFoldedInto() {
        let (sut, tracker, _, _) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        linked.events.forEach { tracker.apply($0) }

        XCTAssertTrue(sut.open(linked.log))

        XCTAssertEqual(sut.navigation.selectedSession, linked.probe)
    }

    func test_open_aSessionThatIsGoneChangesNothing() {
        let (sut, tracker, _, changes) = makeSUT()
        let shown = start("s1", in: tracker)
        sut.select(shown)

        XCTAssertFalse(sut.open(Session.Key(pid: 1, session: "gone")))

        XCTAssertEqual(sut.navigation.selectedSession, shown)
        XCTAssertEqual(changes.count, 1)
    }

    func test_goBack_saysWhetherItMovedAndTellsOnlyWhenItDid() {
        let (sut, tracker, _, changes) = makeSUT()
        let key = start("s1", in: tracker)

        XCTAssertFalse(sut.goBack())
        XCTAssertEqual(changes.count, 0)

        sut.select(key)
        XCTAssertTrue(sut.goBack())
        sut.showEndedSessions()
        XCTAssertTrue(sut.goBack())
        XCTAssertFalse(sut.goBack())
        XCTAssertEqual(changes.count, 4)
    }

    func test_screen_countsAsEndedTodayOnlyWhatWentIdleSinceTheCalendarsMidnight() {
        let (sut, tracker, _, _) = makeSUT()
        tracker.apply(makeEvent(makeSessionStarted("yesterday"), timestamp: startOfDayMs - 1))
        tracker.apply(makeEvent(makeSessionStarted("today"), timestamp: startOfDayMs))

        XCTAssertEqual(sut.screen, .live(.empty, endedToday: 1))
    }

    func test_filter_keepsTheChosenFilterAndTellsOfEachChange() {
        let (sut, _, _, changes) = makeSUT()

        sut.filter(.critical)
        sut.filter(.critical)
        XCTAssertEqual(sut.navigation.sessionFilter, .critical)
        XCTAssertEqual(changes.count, 1, "Expected no change for the filter already in use")

        sut.filter(nil)
        XCTAssertNil(sut.navigation.sessionFilter)
        XCTAssertEqual(changes.count, 2)
    }

    func test_rename_namesTheSessionSavesTheNamesAndTellsOfTheChange() {
        let (sut, _, store, changes) = makeSUT()

        sut.rename(key, to: "Checkout")

        XCTAssertEqual(sut.name(for: key), "Checkout")
        XCTAssertEqual(store.savedNames.last?.entries[key], .init(name: "Checkout", savedAt: nowMs))
        XCTAssertEqual(changes.count, 1)
    }

    func test_name_ofASessionIsTheNameGivenToACopyFoldedIntoIt() {
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        let (sut, tracker, _, _) = makeSUT(names: names("Checkout", for: linked.log))

        linked.events.forEach { tracker.apply($0) }

        XCTAssertEqual(sut.name(for: linked.probe), "Checkout")
        XCTAssertEqual(sut.name(for: linked.log), "Checkout")
    }

    func test_rename_ofASessionReplacesTheNameGivenToACopyFoldedIntoIt() {
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        let (sut, tracker, store, _) = makeSUT(names: names("Checkout", for: linked.log))
        linked.events.forEach { tracker.apply($0) }

        sut.rename(linked.probe, to: "Payments")
        XCTAssertEqual(sut.name(for: linked.probe), "Payments")

        sut.rename(linked.probe, to: "")
        XCTAssertNil(sut.name(for: linked.probe))
        XCTAssertEqual(store.savedNames.last, SessionNames())
    }

    func test_rename_underTheKeyOfACopyFoldedIntoASessionRenamesThatSession() {
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        let (sut, tracker, _, _) = makeSUT(names: names("Checkout", for: linked.probe))
        linked.events.forEach { tracker.apply($0) }

        sut.rename(linked.log, to: "Payments")

        XCTAssertEqual(sut.name(for: linked.probe), "Payments")
    }

    func test_startRenaming_aFoldedCopyEditsTheSessionItWasFoldedInto() {
        let (sut, tracker, _, _) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        linked.events.forEach { tracker.apply($0) }

        sut.startRenaming(linked.log)

        XCTAssertEqual(sut.navigation.renamingSession, linked.probe)
        XCTAssertEqual(sut.navigation.selectedSession, linked.probe)
    }

    func test_commitRenaming_namesTheSessionAndStopsEditing() {
        let (sut, tracker, _, _) = makeSUT()
        let key = start("s1", in: tracker)
        sut.startRenaming(key)

        sut.commitRenaming(to: "  Checkout  ")

        XCTAssertEqual(sut.name(for: key), "Checkout")
        XCTAssertNil(sut.navigation.renamingSession)
    }

    func test_commitRenaming_withoutAnEditDoesNothing() {
        let (sut, tracker, _, changes) = makeSUT()
        let key = start("s1", in: tracker)

        sut.commitRenaming(to: "Checkout")

        XCTAssertNil(sut.name(for: key))
        XCTAssertEqual(changes.count, 0)
    }

    func test_cancelRenaming_keepsTheNameAndTheScreen() {
        let (sut, tracker, _, _) = makeSUT()
        let first = start("s1", in: tracker)
        _ = start("s2", in: tracker)
        sut.rename(first, to: "Checkout")
        sut.startRenaming(first)

        sut.cancelRenaming()

        XCTAssertNil(sut.navigation.renamingSession)
        XCTAssertEqual(sut.name(for: first), "Checkout")
        XCTAssertEqual(sut.navigation.selectedSession, first)
    }

    func test_renaming_endsWhenTheNameChangesUnderIt() {
        let (sut, tracker, _, _) = makeSUT()
        let key = start("s1", in: tracker)
        sut.rename(key, to: "Checkout")
        sut.startRenaming(key)

        sut.rename(key, to: "")

        XCTAssertNil(sut.navigation.renamingSession)
        XCTAssertNil(sut.name(for: key))
    }

    func test_renaming_endsOnceTheSessionIsNoLongerShown() {
        let (sut, tracker, _, _) = makeSUT()
        let first = start("s1", in: tracker)
        let second = start("s2", in: tracker)
        sut.startRenaming(first)

        sut.select(second)
        XCTAssertNil(sut.navigation.renamingSession)

        sut.select(first)
        XCTAssertNil(sut.navigation.renamingSession, "Still editing once the session is shown again")
    }

    func test_sessionsChanged_endsAnEditOnceItsSessionIsFoldedIntoAnother() {
        let (sut, tracker, _, changes) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        tracker.apply(linked.events[1])
        sut.startRenaming(linked.log)
        tracker.apply(linked.events[0])

        sut.sessionsChanged()

        XCTAssertNil(sut.navigation.renamingSession)
        XCTAssertEqual(changes.count, 1, "Expected the caller to tell of the change")
    }

    func test_sessions_carryTheScreenTheNamesTheNumbersAndTheNavigation() {
        let (sut, tracker, _, _) = makeSUT()
        let shown = start("s1", in: tracker)
        let other = start("s2", in: tracker)
        sut.rename(shown, to: "Checkout")
        sut.rename(other, to: "Payments")
        sut.startRenaming(shown)
        sut.filter(.critical)

        let state = sut.sessions

        XCTAssertEqual(state.screen, sut.screen)
        XCTAssertEqual(state.names, [shown: "Checkout"], "Expected only the names of the sessions on the screen")
        XCTAssertEqual(state.numbers, tracker.aggregator.sessionNumbers)
        XCTAssertEqual(state.time, tracker.time)
        XCTAssertEqual(state.renaming, shown)
        XCTAssertEqual(state.filter, .critical)
    }

    func test_sessions_groupedOnlyForAScreenThatListsThem() {
        let (sut, tracker, _, _) = makeSUT()
        let key = start("s1", in: tracker)
        XCTAssertEqual(sut.sessions.groups, tracker.aggregator.groupedBySimulator)

        sut.select(key)
        XCTAssertEqual(sut.sessions.groups, [])

        sut.goBack()
        sut.showEndedSessions()
        XCTAssertEqual(sut.sessions.groups, tracker.aggregator.groupedBySimulator)
    }

    // MARK: - Helpers

    @MainActor
    private final class ChangeCounter {
        private(set) var count = 0
        func changed() { count += 1 }
    }

    /// 08:00 UTC.
    private let nowMs: Double = 1_800_000_000_000
    private var startOfDayMs: Double { nowMs - 8 * 3_600_000 }
    private let key = Session.Key(pid: 1, session: "s1")

    private func start(_ id: SessionID, in tracker: SessionTracker) -> Session.Key {
        tracker.apply(makeEvent(makeSessionStarted(id), timestamp: nowMs))
        return tracker.aggregator.sessionsByRecentActivity.first { $0.key.session == id }!.key
    }

    private func names(_ name: String, for key: Session.Key) -> SessionNames {
        var names = SessionNames()
        names.setName(name, for: key, at: nowMs)
        return names
    }

    private func makeSUT(
        names: SessionNames = SessionNames(), file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: PopoverModel, tracker: SessionTracker, store: SessionNamesStoreSpy, changes: ChangeCounter) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let tracker = SessionTracker(now: { time.now() })
        let store = SessionNamesStoreSpy()
        store.stubbedNames = names
        let naming = SessionNaming(store: store)
        naming.load(since: 0)
        let changes = ChangeCounter()
        let sut = PopoverModel(tracker: tracker, naming: naming, calendar: calendar, changed: changes.changed)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(tracker, file: file, line: line)
        trackForMemoryLeaks(naming, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, tracker, store, changes)
    }
}

import BrimCore
import Foundation
import XCTest

@MainActor
final class InspectorModelTests: XCTestCase {
    func test_init_showsNothingInTheViewLastSaved() {
        let (sut, _, _, _) = makeSUT(savedView: .timing)

        XCTAssertNil(sut.inspectedKey)
        XCTAssertNil(sut.session)
        XCTAssertFalse(sut.isInPopover)
        XCTAssertEqual(sut.view, .timing)
    }

    func test_sessionPreferring_isThePickedSessionElseTheMostRecentlyActiveWithoutChangingAnything() {
        let (sut, tracker, _, changes) = makeSUT()
        XCTAssertNil(sut.session(preferring: nil))
        let picked = start("s1", in: tracker)
        let latest = start("s2", in: tracker, at: nowMs + 1_000)

        XCTAssertEqual(sut.session(preferring: picked)?.key, picked)
        XCTAssertEqual(sut.session(preferring: nil)?.key, latest)
        XCTAssertNil(sut.inspectedKey)
        XCTAssertEqual(changes.count, 0)
    }

    func test_open_inspectsThePickedSessionInThePopover() {
        let (sut, tracker, _, changes) = makeSUT()
        let picked = start("s1", in: tracker)
        start("s2", in: tracker)

        sut.open(preferring: picked)

        XCTAssertEqual(sut.inspectedKey, picked)
        XCTAssertEqual(sut.session?.key, picked)
        XCTAssertTrue(sut.isInPopover)
        XCTAssertEqual(changes.count, 1)
    }

    func test_open_withoutAPickInspectsTheMostRecentlyActiveSession() {
        let (sut, tracker, _, _) = makeSUT()
        start("s1", in: tracker, at: nowMs - 1000)
        let recent = start("s2", in: tracker)

        sut.open(preferring: nil)

        XCTAssertEqual(sut.inspectedKey, recent)
    }

    func test_open_aFoldedCopyInspectsTheSessionItWasFoldedInto() {
        let (sut, tracker, _, _) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        for event in linked.events { tracker.apply(event) }

        sut.open(preferring: linked.log)

        XCTAssertEqual(sut.inspectedKey, linked.probe)
    }

    func test_open_withoutASessionDoesNothing() {
        let (sut, _, _, changes) = makeSUT()

        XCTAssertFalse(sut.canOpen)
        sut.open(preferring: Session.Key(pid: 1, session: "gone"))

        XCTAssertNil(sut.inspectedKey)
        XCTAssertFalse(sut.isInPopover)
        XCTAssertEqual(changes.count, 0)
    }

    func test_canOpen_withASession() {
        let (sut, tracker, _, _) = makeSUT()
        start("s1", in: tracker)

        XCTAssertTrue(sut.canOpen)
    }

    func test_moveToWindow_leavesThePopoverAndKeepsTheSession() {
        let (sut, tracker, _, changes) = makeSUT()
        let key = start("s1", in: tracker)
        sut.open(preferring: key)

        sut.moveToWindow()

        XCTAssertFalse(sut.isInPopover)
        XCTAssertEqual(sut.session?.key, key)
        XCTAssertEqual(changes.count, 2)
    }

    func test_closePane_leavesThePopoverAndKeepsTheSession() {
        let (sut, tracker, _, changes) = makeSUT()
        let key = start("s1", in: tracker)
        sut.open(preferring: key)

        sut.closePane()

        XCTAssertFalse(sut.isInPopover)
        XCTAssertEqual(sut.inspectedKey, key)
        XCTAssertEqual(changes.count, 2)
    }

    func test_sessionsChanged_closesThePaneOnceTheSessionIsGone() {
        let (sut, tracker, _, _) = makeSUT()
        sut.open(preferring: start("s1", in: tracker))

        tracker.removeAllSessions()
        sut.sessionsChanged()

        XCTAssertNil(sut.session)
        XCTAssertFalse(sut.isInPopover)
    }

    func test_sessionsChanged_keepsThePaneWhileTheSessionIsThere() {
        let (sut, tracker, _, _) = makeSUT()
        sut.open(preferring: start("s1", in: tracker))

        start("s2", in: tracker)
        sut.sessionsChanged()

        XCTAssertTrue(sut.isInPopover)
    }

    func test_setView_savesItAndTellsOfTheChange() {
        let (sut, _, store, changes) = makeSUT()

        sut.setView(.timing)

        XCTAssertEqual(sut.view, .timing)
        XCTAssertEqual(store.saved, [.timing])
        XCTAssertEqual(changes.count, 1)
    }

    func test_setView_toTheSameViewDoesNothing() {
        let (sut, _, store, changes) = makeSUT()

        sut.setView(.tokens)

        XCTAssertEqual(store.saved, [])
        XCTAssertEqual(changes.count, 0)
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    private func makeSUT(
        savedView: InspectorView = .tokens, file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: InspectorModel, tracker: SessionTracker, store: InspectorViewStoreSpy, changes: ChangeCounter) {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let tracker = SessionTracker(now: { time.now() })
        let store = InspectorViewStoreSpy(view: savedView)
        let changes = ChangeCounter()
        let sut = InspectorModel(tracker: tracker, store: store, changed: changes.changed)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(tracker, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, tracker, store, changes)
    }

    @discardableResult
    private func start(_ id: SessionID, in tracker: SessionTracker, at timestamp: Double? = nil) -> Session.Key {
        tracker.apply(makeEvent(makeSessionStarted(id), timestamp: timestamp ?? nowMs))
        return tracker.aggregator.sessionsByRecentActivity.first { $0.key.session == id }!.key
    }

    @MainActor
    private final class ChangeCounter {
        private(set) var count = 0

        func changed() {
            count += 1
        }
    }
}

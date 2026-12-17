import BrimCore
import Foundation
import XCTest

@MainActor
final class CompareModelTests: XCTestCase {
    func test_init_choosesNoRuns() {
        let (sut, _, _) = makeSUT()

        XCTAssertNil(sut.a)
        XCTAssertNil(sut.b)
        XCTAssertEqual(sut.comparableSessions, [])
        XCTAssertFalse(sut.canOpen)
    }

    func test_comparableSessions_areTheSessionsWithATokenTotalMostRecentlyActiveFirst() {
        let (sut, tracker, _) = makeSUT()
        let older = run("s1", in: tracker, at: nowMs - 2000)
        run("s2", usage: nil, in: tracker, at: nowMs - 1000)
        let recent = run("s3", in: tracker, at: nowMs)

        XCTAssertEqual(sut.comparableSessions.map(\.key), [recent, older])
    }

    func test_canOpen_withTwoComparableRuns() {
        let (sut, tracker, _) = makeSUT()
        run("s1", in: tracker, at: nowMs - 1000)
        XCTAssertFalse(sut.canOpen)

        run("s2", in: tracker, at: nowMs)
        XCTAssertTrue(sut.canOpen)
    }

    func test_choose_setsBToTheSessionAndAToTheLatestRunOfTheSameAppStartedBefore() {
        let (sut, tracker, changes) = makeSUT()
        let sameApp = run("s1", process: "Planner", in: tracker, at: nowMs - 3000)
        run("s2", process: "Other", in: tracker, at: nowMs - 2000)
        let b = run("s3", process: "Planner", in: tracker, at: nowMs - 1000)
        run("s4", process: "Planner", in: tracker, at: nowMs)

        sut.choose(b: b)

        XCTAssertEqual(sut.b?.key, b)
        XCTAssertEqual(sut.a?.key, sameApp)
        XCTAssertEqual(changes.count, 1)
    }

    func test_choose_withoutTheSameAppTakesTheLatestRunStartedBefore() {
        let (sut, tracker, _) = makeSUT()
        run("s1", process: "Other", in: tracker, at: nowMs - 3000)
        let latestBefore = run("s2", process: "Another", in: tracker, at: nowMs - 2000)
        let b = run("s3", process: "Planner", in: tracker, at: nowMs - 1000)

        sut.choose(b: b)

        XCTAssertEqual(sut.a?.key, latestBefore)
    }

    func test_choose_prefersARunStartedBeforeBOverAMoreRecentOne() {
        let (sut, tracker, _) = makeSUT()
        let before = run("s1", in: tracker, at: nowMs - 2000)
        let b = run("s2", in: tracker, at: nowMs - 1000)
        run("s3", in: tracker, at: nowMs)

        sut.choose(b: b)

        XCTAssertEqual(sut.a?.key, before)
    }

    func test_choose_takesTheLatestStartedRunBeforeBNotTheMostRecentlyActive() {
        let (sut, tracker, _) = makeSUT()
        let longRunning = run("s1", in: tracker, at: nowMs - 3000)
        let latestStarted = run("s2", in: tracker, at: nowMs - 2000)
        let b = run("s3", in: tracker, at: nowMs - 1000)
        tracker.apply(
            makeEvent(makeRequestCompleted("s1", "s1-r2", usage: total(1_200)), origin: Event.Origin(pid: 4242, process: "App"), timestamp: nowMs))
        XCTAssertEqual(sut.comparableSessions.first?.key, longRunning)

        sut.choose(b: b)

        XCTAssertEqual(sut.a?.key, latestStarted)
    }

    func test_choose_withNoRunStartedBeforeTakesAnyOtherRun() {
        let (sut, tracker, _) = makeSUT()
        let b = run("s1", in: tracker, at: nowMs - 1000)
        let later = run("s2", in: tracker, at: nowMs)

        sut.choose(b: b)

        XCTAssertEqual(sut.a?.key, later)
    }

    func test_choose_withoutASessionTakesTheMostRecentlyActiveRunForB() {
        let (sut, tracker, _) = makeSUT()
        let a = run("s1", in: tracker, at: nowMs - 1000)
        let recent = run("s2", in: tracker, at: nowMs)

        sut.choose(b: nil)

        XCTAssertEqual(sut.b?.key, recent)
        XCTAssertEqual(sut.a?.key, a)
    }

    func test_choose_takesBEvenWithoutTokenCounts() {
        let (sut, tracker, _) = makeSUT()
        let a = run("s1", in: tracker, at: nowMs - 1000)
        let unmeasured = start("s2", in: tracker, at: nowMs)

        sut.choose(b: unmeasured)

        XCTAssertEqual(sut.b?.key, unmeasured)
        XCTAssertEqual(sut.a?.key, a)
    }

    func test_choose_withNothingToCompareChoosesNothing() {
        let (sut, tracker, changes) = makeSUT()
        start("s1", in: tracker, at: nowMs)

        sut.choose(b: nil)

        XCTAssertNil(sut.a)
        XCTAssertNil(sut.b)
        XCTAssertEqual(changes.count, 0)
    }

    func test_choose_keepsTheChosenRunsWhenOpenedWithoutASession() {
        let (sut, tracker, changes) = makeSUT()
        let first = run("s1", in: tracker, at: nowMs - 2000)
        let second = run("s2", in: tracker, at: nowMs - 1000)
        run("s3", in: tracker, at: nowMs)
        sut.setA(second)
        sut.setB(first)

        sut.choose(b: nil)

        XCTAssertEqual(sut.a?.key, second)
        XCTAssertEqual(sut.b?.key, first)
        XCTAssertEqual(changes.count, 2)
    }

    func test_choose_keepsAWhenBFollowsTheEntry() {
        let (sut, tracker, _) = makeSUT()
        let kept = run("s1", in: tracker, at: nowMs - 2000)
        run("s2", in: tracker, at: nowMs - 1000)
        let entry = run("s3", in: tracker, at: nowMs)
        sut.setA(kept)

        sut.choose(b: entry)

        XCTAssertEqual(sut.a?.key, kept)
        XCTAssertEqual(sut.b?.key, entry)
    }

    func test_choose_choosesAAgainWhenItIsTheNewB() {
        let (sut, tracker, _) = makeSUT()
        let earlier = run("s1", in: tracker, at: nowMs - 1000)
        let entry = run("s2", in: tracker, at: nowMs)
        sut.setA(entry)

        sut.choose(b: entry)

        XCTAssertEqual(sut.a?.key, earlier)
        XCTAssertEqual(sut.b?.key, entry)
    }

    func test_choose_choosesAAgainOnceItsSessionIsGone() {
        let (sut, tracker, _) = makeSUT()
        let gone = run("s1", in: tracker, at: nowMs - 1000)
        run("s2", in: tracker, at: nowMs)
        sut.choose(b: nil)
        XCTAssertEqual(sut.a?.key, gone)

        tracker.removeAllSessions()
        XCTAssertNil(sut.a)
        XCTAssertNil(sut.b)

        let a = run("s3", in: tracker, at: nowMs + 1000)
        let b = run("s4", in: tracker, at: nowMs + 2000)
        sut.choose(b: nil)

        XCTAssertEqual(sut.a?.key, a)
        XCTAssertEqual(sut.b?.key, b)
    }

    func test_choose_aFoldedCopyChoosesTheSessionItWasFoldedInto() {
        let (sut, tracker, _) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        for event in linked.events { tracker.apply(event) }

        sut.choose(b: linked.log)

        XCTAssertEqual(sut.b?.key, linked.probe)
    }

    func test_setA_aFoldedCopyChoosesTheSessionItWasFoldedInto() {
        let (sut, tracker, _) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        for event in linked.events { tracker.apply(event) }

        sut.setA(linked.log)

        XCTAssertEqual(sut.a?.key, linked.probe)
    }

    func test_setAAndSetB_tellOfAChangeOnlyWhenTheRunChanges() {
        let (sut, tracker, changes) = makeSUT()
        let a = run("s1", in: tracker, at: nowMs - 1000)
        let b = run("s2", in: tracker, at: nowMs)

        sut.setA(a)
        sut.setB(b)
        sut.setA(a)
        sut.setB(b)

        XCTAssertEqual(sut.a?.key, a)
        XCTAssertEqual(sut.b?.key, b)
        XCTAssertEqual(changes.count, 2)
    }

    func test_setA_canChooseTheSameRunAsB() {
        let (sut, tracker, _) = makeSUT()
        let only = run("s1", in: tracker, at: nowMs)
        sut.setB(only)

        sut.setA(only)

        XCTAssertEqual(sut.a?.key, only)
        XCTAssertEqual(sut.b?.key, only)
    }

    func test_swap_exchangesAAndB() {
        let (sut, tracker, changes) = makeSUT()
        let a = run("s1", in: tracker, at: nowMs - 1000)
        let b = run("s2", in: tracker, at: nowMs)
        sut.choose(b: b)

        sut.swap()

        XCTAssertEqual(sut.a?.key, b)
        XCTAssertEqual(sut.b?.key, a)
        XCTAssertEqual(changes.count, 2)
    }

    func test_open_choosesTheRunsAndGrowsThePopover() {
        let (sut, tracker, changes) = makeSUT()
        let a = run("s1", in: tracker, at: nowMs - 1000)
        let b = run("s2", in: tracker, at: nowMs)

        sut.open(preferring: nil)

        XCTAssertEqual(sut.a?.key, a)
        XCTAssertEqual(sut.b?.key, b)
        XCTAssertTrue(sut.isInPopover)
        XCTAssertEqual(changes.count, 1)
    }

    func test_open_withFewerThanTwoRunsDoesNothing() {
        let (sut, tracker, changes) = makeSUT()
        let only = run("s1", in: tracker, at: nowMs)

        sut.open(preferring: only)

        XCTAssertNil(sut.b)
        XCTAssertFalse(sut.isInPopover)
        XCTAssertEqual(changes.count, 0)
    }

    func test_moveToWindowAndClosePane_leaveThePopoverAndKeepTheRuns() {
        let (sut, tracker, changes) = makeSUT()
        run("s1", in: tracker, at: nowMs - 1000)
        let b = run("s2", in: tracker, at: nowMs)
        sut.open(preferring: nil)

        sut.moveToWindow()
        XCTAssertFalse(sut.isInPopover)
        XCTAssertEqual(sut.b?.key, b)

        sut.open(preferring: nil)
        sut.closePane()
        XCTAssertFalse(sut.isInPopover)
        XCTAssertEqual(sut.b?.key, b)
        XCTAssertEqual(changes.count, 4)
    }

    func test_closePane_outsideThePopoverDoesNothing() {
        let (sut, _, changes) = makeSUT()

        sut.closePane()

        XCTAssertEqual(changes.count, 0)
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: CompareModel, tracker: SessionTracker, changes: ChangeCounter) {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let tracker = SessionTracker(now: { time.now() })
        let changes = ChangeCounter()
        let sut = CompareModel(tracker: tracker, changed: changes.changed)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(tracker, file: file, line: line)
        return (sut, tracker, changes)
    }

    /// A session of `process` started at `timestamp` with one completed request, by default with a token total.
    @discardableResult
    private func run(
        _ id: SessionID, process: String = "App", usage: Event.TokenUsage? = total(1_000), in tracker: SessionTracker, at timestamp: Double
    ) -> Session.Key {
        let origin = Event.Origin(pid: 4242, process: process)
        tracker.apply(makeEvent(makeSessionStarted(id), origin: origin, timestamp: timestamp))
        tracker.apply(
            makeEvent(makeRequestCompleted(id, RequestID(rawValue: "\(id.rawValue)-r1"), usage: usage), origin: origin, timestamp: timestamp))
        return key(of: id, in: tracker)
    }

    @discardableResult
    private func start(_ id: SessionID, in tracker: SessionTracker, at timestamp: Double) -> Session.Key {
        tracker.apply(makeEvent(makeSessionStarted(id), timestamp: timestamp))
        return key(of: id, in: tracker)
    }

    private func key(of id: SessionID, in tracker: SessionTracker) -> Session.Key {
        tracker.aggregator.sessionsByRecentActivity.first { $0.key.session == id }!.key
    }

    @MainActor
    private final class ChangeCounter {
        private(set) var count = 0

        func changed() {
            count += 1
        }
    }
}

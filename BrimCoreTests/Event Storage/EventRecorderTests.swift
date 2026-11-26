import BrimCore
import Foundation
import XCTest

@MainActor
final class EventRecorderTests: XCTestCase {
    func test_save_keepsTheEventsInArrivalOrder() async {
        let (sut, store, _, _) = makeSUT()
        let events = (1...20).map { makeEvent(makeRequestStarted("s1", RequestID(rawValue: "r\($0)")), timestamp: nowMs) }

        events.forEach(sut.save)

        await assertEventually { store.insertedEvents == events }
    }

    func test_save_whenASaveFailsReportsItAndSavesLaterEvents() async {
        let (sut, store, failures, _) = makeSUT()
        let first = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)
        let second = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)
        store.stub { $0.insertion = .failure(anyError()) }

        sut.save(first)
        await assertEventually { failures.errors.count == 1 }
        store.stub { $0.insertion = .success(()) }
        sut.save(second)

        await assertEventually { store.insertedEvents == [first, second] }
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    func test_restore_appliesRetentionAndGivesTheStoredEvents() async {
        let (sut, store, _, _) = makeSUT()
        let stored = StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)], unreadable: 3)
        store.stub { $0.retrieval = .success(stored) }

        let restored = await sut.restore(retentionDays: 2)

        XCTAssertEqual(restored, stored)
        XCTAssertEqual(sut.restored.events, 1)
        XCTAssertEqual(sut.restored.unreadable, 3)
        XCTAssertEqual(store.messages, [.deleteEvents(before: nowMs - 2 * dayMs), .removeCapturedText, .retrieve(since: nowMs - dayMs)])
    }

    func test_restore_whenItFailsReportsTheFailureAndGivesNothing() async {
        let (sut, store, failures, _) = makeSUT()
        store.stub { $0.retrieval = .failure(anyError()) }

        let restored = await sut.restore(retentionDays: 7)

        XCTAssertNil(restored)
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
        XCTAssertEqual(sut.restored.events, 0)
        XCTAssertEqual(sut.restored.unreadable, 0)
    }

    func test_restore_givesTheEventsOnlyOnce() async {
        let (sut, store, _, _) = makeSUT()
        store.stub { $0.retrieval = .success(StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)])) }

        _ = await sut.restore(retentionDays: 7)
        let second = await sut.restore(retentionDays: 7)

        XCTAssertNil(second)
        XCTAssertEqual(store.messages.filter { if case .retrieve = $0 { true } else { false } }.count, 1)
    }

    func test_restore_withoutAHistoryGivesNothing() async {
        let failures = StoreFailureSpy()
        let sut = EventRecorder(history: nil, failed: failures.report)
        trackForMemoryLeaks(sut)

        let restored = await sut.restore(retentionDays: 7)

        XCTAssertNil(restored)
        XCTAssertTrue(failures.errors.isEmpty)
    }

    func test_applyRetentionIfDue_appliesItOnceADayFromLaunch() async {
        let (sut, store, _, time) = makeSUT()

        time.advance(by: .seconds(86_399))
        sut.applyRetentionIfDue(days: 3)
        time.advance(by: .seconds(1))
        sut.applyRetentionIfDue(days: 3)
        await assertEventually { store.messages.count == 1 }
        time.advance(by: .seconds(86_399))
        sut.applyRetentionIfDue(days: 3)
        time.advance(by: .seconds(1))
        sut.applyRetentionIfDue(days: 3)

        let oneDay = nowMs + dayMs - 3 * dayMs
        await assertEventually { store.messages.count == 2 }
        XCTAssertEqual(store.messages, [.deleteEvents(before: oneDay), .deleteEvents(before: oneDay + dayMs)])
    }

    func test_applyRetentionIfDue_whenItFailsReportsTheFailure() async {
        let (sut, store, failures, time) = makeSUT()
        store.stub { $0.deletion = .failure(anyError()) }

        time.advance(by: .seconds(86_400))
        sut.applyRetentionIfDue(days: 7)

        await assertEventually { failures.errors.count == 1 }
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let dayMs: Double = 86_400_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: EventRecorder, store: EventStoreSpy, failures: StoreFailureSpy, time: TimeSpy) {
        let store = EventStoreSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let history = EventHistory(store: store, now: { time.now() })
        let failures = StoreFailureSpy()
        let sut = EventRecorder(history: history, now: { time.now() }, failed: failures.report)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(history, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, store, failures, time)
    }
}

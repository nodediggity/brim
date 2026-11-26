import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelHistoryTests: XCTestCase {
    func test_restore_appliesTheStoredEventsInOrderAndKeepsTheirCounts() async {
        let (sut, store, _) = makeSUT()
        let first = makeEvent(makeRequestStarted("s1", "r1"), timestamp: nowMs - 1_000)
        let second = makeEvent(makeRequestStarted("s1", "r2"), timestamp: nowMs - 1_000)
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second], unreadable: 3)) }

        await sut.restore()

        XCTAssertEqual(sut.aggregator.mostRecentlyActive?.requests.map(\.id), ["r1", "r2"])
        XCTAssertEqual(sut.restored.events, 2)
        XCTAssertEqual(sut.restored.unreadable, 3)
    }

    func test_restore_appliesTheDefaultRetentionAndSavesNothingAgain() async {
        let (sut, store, _) = makeSUT()
        store.stub { $0.retrieval = .success(StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)])) }

        await sut.restore()

        XCTAssertEqual(store.messages, [.deleteEvents(before: nowMs - 7 * dayMs), .removeCapturedText, .retrieve(since: nowMs - dayMs)])
    }

    func test_restore_whenItFailsReportsTheFailureAndLeavesTheModelEmpty() async {
        let (sut, store, failures) = makeSUT()
        store.stub { $0.retrieval = .failure(anyError()) }

        await sut.restore()

        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
        XCTAssertTrue(sut.aggregator.sessionsByRecentActivity.isEmpty)
        XCTAssertEqual(sut.restored.events, 0)
        XCTAssertEqual(sut.restored.unreadable, 0)
    }

    func test_consume_savesTheEventsAsTheStoragePolicyAllows() async {
        let (sut, store, _) = makeSUT()
        let source = EventSourceSpy()

        sut.consume(source)
        source.send(requestWithText())

        await assertEventually { store.insertedEvents == [requestWithoutText()] }
    }

    func test_tick_appliesRetentionOnceADayFromLaunch() async {
        let (sut, store, _, time) = makeSUTWithTime()

        time.advance(by: .seconds(86_399))
        sut.tick()
        time.advance(by: .seconds(1))
        sut.tick()
        await assertEventually { store.messages.count == 1 }
        time.advance(by: .seconds(86_399))
        sut.tick()
        time.advance(by: .seconds(1))
        sut.tick()

        let oneDay = nowMs + dayMs - 7 * dayMs
        await assertEventually { store.messages.count == 2 }
        XCTAssertEqual(store.messages, [.deleteEvents(before: oneDay), .deleteEvents(before: oneDay + dayMs)])
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let dayMs: Double = 86_400_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: LiveModel, store: EventStoreSpy, failures: StoreFailureSpy) {
        let (sut, store, failures, _) = makeSUTWithTime(file: file, line: line)
        return (sut, store, failures)
    }

    private func makeSUTWithTime(file: StaticString = #filePath, line: UInt = #line) -> (sut: LiveModel, store: EventStoreSpy, failures: StoreFailureSpy, time: TimeSpy) {
        let store = EventStoreSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let history = EventHistory(store: store, now: { time.now() })
        let failures = StoreFailureSpy()
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy(), history: history, now: { time.now() }, storeFailed: failures.report)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(history, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, store, failures, time)
    }
}

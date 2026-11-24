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

    func test_restore_runsOnlyOnce() async {
        let (sut, store, _) = makeSUT()
        store.stub { $0.retrieval = .success(StoredEvents(events: [makeEvent(makeRequestStarted("s1", "r1"), timestamp: nowMs)])) }

        await sut.restore()
        await sut.restore()

        XCTAssertEqual(sut.aggregator.mostRecentlyActive?.requests.count, 1)
        XCTAssertEqual(store.messages.filter { if case .retrieve = $0 { true } else { false } }.count, 1)
    }

    func test_restore_withoutAHistoryRestoresNothing() async {
        let view = MenuBarGlyphViewSpy()
        let failures = StoreFailureSpy()
        let sut = LiveModel(menuBar: view, storeFailed: failures.report)
        trackForMemoryLeaks(sut)

        await sut.restore()

        XCTAssertTrue(sut.aggregator.sessionsByRecentActivity.isEmpty)
        XCTAssertTrue(failures.errors.isEmpty)
    }

    func test_consume_savesTheSourcesEventsInArrivalOrder() async {
        let (sut, store, _) = makeSUT()
        let source = EventSourceSpy()
        let events = (1...20).map { makeEvent(makeRequestStarted("s1", RequestID(rawValue: "r\($0)")), timestamp: nowMs) }

        sut.consume(source)
        events.forEach(source.send)

        await assertEventually { store.insertedEvents == events }
    }

    func test_consume_savesTheEventsAsTheStoragePolicyAllows() async {
        let (sut, store, _) = makeSUT()
        let source = EventSourceSpy()

        sut.consume(source)
        source.send(requestWithText())

        await assertEventually { store.insertedEvents == [requestWithoutText()] }
    }

    func test_consume_neverSavesTheDemosEvents() async {
        let (sut, store, _) = makeSUT()
        let demo = EventSourceSpy(kind: .demo)
        let probe = EventSourceSpy(kind: .probe)
        let probeEvent = makeEvent(makeSessionStarted("s2"), source: .probe, timestamp: nowMs)

        sut.consume(demo)
        demo.send(makeEvent(makeSessionStarted("s1"), source: .demo, timestamp: nowMs))
        await assertEventually { sut.aggregator.sessionsByRecentActivity.count == 1 }
        sut.consume(probe)
        probe.send(probeEvent)

        await assertEventually { store.insertedEvents == [probeEvent] }
    }

    func test_consume_whenASaveFailsReportsItAndSavesLaterEvents() async {
        let (sut, store, failures) = makeSUT()
        let source = EventSourceSpy()
        let first = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)
        let second = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)
        store.stub { $0.insertion = .failure(anyError()) }

        sut.consume(source)
        source.send(first)
        await assertEventually { failures.errors.count == 1 }
        store.stub { $0.insertion = .success(()) }
        source.send(second)

        await assertEventually { store.insertedEvents == [first, second] }
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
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

    func test_tick_whenRetentionFailsReportsTheFailure() async {
        let (sut, store, failures, time) = makeSUTWithTime()
        store.stub { $0.deletion = .failure(anyError()) }

        time.advance(by: .seconds(86_400))
        sut.tick()

        await assertEventually { failures.errors.count == 1 }
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    // MARK: - Helpers

    @MainActor
    private final class StoreFailureSpy {
        private(set) var errors: [any Error] = []

        func report(_ error: any Error) {
            errors.append(error)
        }
    }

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

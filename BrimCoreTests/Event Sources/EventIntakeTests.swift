import BrimCore
import Foundation
import XCTest

@MainActor
final class EventIntakeTests: XCTestCase {
    func test_consume_startsTheSourceAndKeepsItAlive() async throws {
        let (sut, _, _) = makeSUT()
        weak var weakSource: EventSourceSpy?

        do {
            let source = EventSourceSpy()
            weakSource = source
            sut.consume(source)
            await assertEventually { source.startCount == 1 }
        }
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertNotNil(weakSource, "Expected the intake to keep the source it consumes")
    }

    func test_consume_leavesASourceOfAKindTurnedOffUnstarted() async throws {
        let (sut, _, _) = makeSUT()
        let log = EventSourceSpy(kind: .log)
        let probe = EventSourceSpy(kind: .probe)

        sut.setEnabled(false, for: .log)
        sut.consume(log)
        sut.consume(probe)

        await assertEventually { probe.startCount == 1 }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(log.controls, [])
    }

    func test_setEnabled_stopsAndStartsTheSourcesOfThatKindInTheOrderAsked() async {
        let (sut, _, _) = makeSUT()
        let log = EventSourceSpy(kind: .log)
        let probe = EventSourceSpy(kind: .probe)
        sut.consume(log)
        sut.consume(probe)

        sut.setEnabled(false, for: .log)
        sut.setEnabled(true, for: .log)
        sut.setEnabled(true, for: .log)
        sut.setEnabled(false, for: .log)

        await assertEventually { log.controls == [.start, .stop, .start, .stop] }
        XCTAssertEqual(probe.controls, [.start])
    }

    func test_consume_givesASourceThePredicateInUseBeforeStartingIt() async {
        let (sut, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)

        sut.setLogPredicateOverride("subsystem == \"x\"")
        sut.consume(source)

        await assertEventually { source.controls == [.predicate("subsystem == \"x\""), .start] }
    }

    func test_setLogPredicateOverride_reachesTheSourcesInOrderWithTheirStartsAndStops() async {
        let (sut, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        sut.setEnabled(false, for: .log)
        sut.setLogPredicateOverride("a")
        sut.setLogPredicateOverride("a")
        sut.setEnabled(true, for: .log)
        sut.setLogPredicateOverride(nil)

        await assertEventually { source.controls == [.start, .stop, .predicate("a"), .start, .predicate(nil)] }
    }

    func test_consume_appliesAndRecordsEachEventAsThePolicyAllows() async {
        let (sut, output, _) = makeSUT()
        let source = EventSourceSpy()
        sut.consume(source)

        source.send(requestWithText())

        await assertEventually { output.recorded == [requestWithoutText()] }
        XCTAssertEqual(output.applied, [requestWithoutText()])
    }

    func test_consume_appliesTheEventsAsTheGivenPolicyAllows() async {
        let (sut, output, _) = makeSUT(policy: { StoragePolicy(captureText: true) })
        let source = EventSourceSpy()
        sut.consume(source)

        source.send(requestWithText())

        await assertEventually { output.applied == [requestWithText()] }
    }

    func test_consume_readsThePolicyAsEachEventArrives() async {
        let policy = PolicyStub()
        let (sut, output, _) = makeSUT(policy: policy.current)
        let source = EventSourceSpy()
        sut.consume(source)

        source.send(requestWithText())
        await assertEventually { output.recorded == [requestWithoutText()] }
        policy.captureText = true
        source.send(requestWithText())

        await assertEventually { output.recorded == [requestWithoutText(), requestWithText()] }
        XCTAssertEqual(output.applied, [requestWithoutText(), requestWithText()])
    }

    func test_consume_dropsTheEventsThePolicyDrops() async {
        let (sut, output, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        let kept = makeEvent(makeSessionStarted("s1"), source: .log, timestamp: nowMs - 120)
        sut.consume(source)

        source.send(makeEvent(.unknown(type: "x"), source: .log, timestamp: nowMs - 500))
        source.send(kept)

        await assertEventually { output.recorded == [kept] }
        XCTAssertEqual(output.applied, [kept])
        XCTAssertEqual(sut.latency.count, 1)
        XCTAssertEqual(sut.latency.percentile(50), 120)
    }

    func test_consume_timesEachKeptEventFromItsTimestamp() async {
        for kind in [Event.SourceKind.probe, .log, .trace] {
            let (sut, _, _) = makeSUT()
            let source = EventSourceSpy(kind: kind)
            sut.consume(source)

            source.send(makeEvent(makeSessionStarted("s1"), source: kind, timestamp: nowMs - 120))

            await assertEventually { sut.latency.count == 1 }
            XCTAssertEqual(sut.latency.percentile(50), 120, "For \(kind)")
        }
    }

    func test_setPaused_keepsWhenItPausedAndSaysWhetherItChanged() {
        let (sut, _, time) = makeSUT()
        time.advance(by: .seconds(30))

        XCTAssertFalse(sut.isPaused)
        XCTAssertTrue(sut.setPaused(true))
        let pausedAt = time.now()
        time.advance(by: .seconds(30))
        XCTAssertFalse(sut.setPaused(true))
        XCTAssertEqual(sut.pausedAt, pausedAt)
        XCTAssertTrue(sut.isPaused)

        XCTAssertTrue(sut.setPaused(false))
        XCTAssertNil(sut.pausedAt)
        XCTAssertFalse(sut.setPaused(false))
    }

    func test_consume_whilePausedDropsEventsWithoutTimingThem() async throws {
        let (sut, output, _) = makeSUT()
        let source = EventSourceSpy()
        let kept = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)
        sut.consume(source)

        sut.setPaused(true)
        source.send(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        try await Task.sleep(for: .milliseconds(50))
        sut.setPaused(false)
        source.send(kept)

        await assertEventually { output.recorded == [kept] }
        XCTAssertEqual(output.applied, [kept])
        XCTAssertEqual(sut.latency.count, 1)
    }

    func test_consume_keepsEachSourcesLatestHealthAndTellsOfEachChange() async {
        let (sut, output, _) = makeSUT()
        let probe = EventSourceSpy(kind: .probe)
        let log = EventSourceSpy(kind: .log)
        sut.consume(probe)
        sut.consume(log)

        probe.send(.running)
        probe.send(.reconnecting(attempt: 2))
        log.send(.finished)

        await assertEventually { sut.sourceHealth == [.probe: .reconnecting(attempt: 2), .log: .finished] }
        XCTAssertEqual(output.healthChanges, 3)
    }

    func test_consume_whilePausedStillKeepsTheSourcesHealth() async {
        let (sut, _, _) = makeSUT()
        let source = EventSourceSpy()
        sut.consume(source)

        sut.setPaused(true)
        source.send(.reconnecting(attempt: 1))

        await assertEventually { sut.sourceHealth[.probe] == .reconnecting(attempt: 1) }
    }

    // MARK: - Helpers

    @MainActor
    private final class OutputSpy {
        private(set) var applied: [Event] = []
        private(set) var recorded: [Event] = []
        private(set) var healthChanges = 0

        func apply(_ event: Event) { applied.append(event) }
        func record(_ event: Event) { recorded.append(event) }
        func healthChanged() { healthChanges += 1 }
    }

    private let nowMs: Double = 1_800_000_000_000

    @MainActor
    private final class PolicyStub {
        var captureText = false

        func current() -> StoragePolicy { StoragePolicy(captureText: captureText) }
    }

    private func makeSUT(policy: @escaping @MainActor () -> StoragePolicy = { StoragePolicy() }, file: StaticString = #filePath, line: UInt = #line)
        -> (sut: EventIntake, output: OutputSpy, time: TimeSpy)
    {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let output = OutputSpy()
        let sut = EventIntake(
            policy: policy, now: { time.now() }, apply: output.apply, record: output.record, healthChanged: output.healthChanged)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(output, file: file, line: line)
        return (sut, output, time)
    }
}

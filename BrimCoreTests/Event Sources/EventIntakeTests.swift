import BrimCore
import Foundation
import XCTest

@MainActor
final class EventIntakeTests: XCTestCase {
    func test_consume_startsTheSourceAndKeepsItAlive() async throws {
        let (sut, _) = makeSUT()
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

    func test_consume_appliesEachEventAsThePolicyAllowsAndRecordsItAsItArrived() async {
        let (sut, output) = makeSUT()
        let source = EventSourceSpy()
        sut.consume(source)

        source.send(requestWithText())

        await assertEventually { output.recorded == [requestWithText()] }
        XCTAssertEqual(output.applied, [requestWithoutText()])
    }

    func test_consume_appliesTheEventsAsTheGivenPolicyAllows() async {
        let (sut, output) = makeSUT(policy: StoragePolicy(captureText: true))
        let source = EventSourceSpy()
        sut.consume(source)

        source.send(requestWithText())

        await assertEventually { output.applied == [requestWithText()] }
    }

    func test_consume_dropsTheEventsThePolicyDrops() async {
        let (sut, output) = makeSUT()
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
            let (sut, _) = makeSUT()
            let source = EventSourceSpy(kind: kind)
            sut.consume(source)

            source.send(makeEvent(makeSessionStarted("s1"), source: kind, timestamp: nowMs - 120))

            await assertEventually { sut.latency.count == 1 }
            XCTAssertEqual(sut.latency.percentile(50), 120, "For \(kind)")
        }
    }

    func test_consume_whilePausedDropsEventsWithoutTimingThem() async throws {
        let (sut, output) = makeSUT()
        let source = EventSourceSpy()
        let kept = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)
        sut.consume(source)

        output.isPaused = true
        source.send(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        try await Task.sleep(for: .milliseconds(50))
        output.isPaused = false
        source.send(kept)

        await assertEventually { output.recorded == [kept] }
        XCTAssertEqual(output.applied, [kept])
        XCTAssertEqual(sut.latency.count, 1)
    }

    func test_consume_keepsEachSourcesLatestHealthAndTellsOfEachChange() async {
        let (sut, output) = makeSUT()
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
        let (sut, output) = makeSUT()
        let source = EventSourceSpy()
        sut.consume(source)

        output.isPaused = true
        source.send(.reconnecting(attempt: 1))

        await assertEventually { sut.sourceHealth[.probe] == .reconnecting(attempt: 1) }
    }

    // MARK: - Helpers

    @MainActor
    private final class OutputSpy {
        var isPaused = false
        private(set) var applied: [Event] = []
        private(set) var recorded: [Event] = []
        private(set) var healthChanges = 0

        func apply(_ event: Event) { applied.append(event) }
        func record(_ event: Event) { recorded.append(event) }
        func healthChanged() { healthChanges += 1 }
    }

    private let nowMs: Double = 1_800_000_000_000

    private func makeSUT(policy: StoragePolicy = StoragePolicy(), file: StaticString = #filePath, line: UInt = #line) -> (sut: EventIntake, output: OutputSpy) {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let output = OutputSpy()
        let sut = EventIntake(
            policy: policy, now: { time.now() }, isPaused: { output.isPaused }, apply: output.apply, record: output.record, healthChanged: output.healthChanged)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(output, file: file, line: line)
        return (sut, output)
    }
}

import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelTests: XCTestCase {
    func test_apply_showsTheEventsSessionOnTheMenuBar() {
        let (sut, view, _) = makeSUT()

        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))

        XCTAssertEqual(view.glyphs.last?.style, .ok)
        XCTAssertEqual(view.glyphs.last?.rows.map(\.text), ["—"])
        XCTAssertEqual(view.glyphs.last?.accessibilityLabel, "Notes, context use unknown.")
    }

    func test_apply_runsTheStoragePolicyFirst() {
        let (sut, _, _) = makeSUT()

        sut.apply(makeEvent(makeRequestCompleted("s1", "r1", text: .init(prompt: "secret")), origin: notes, timestamp: nowMs))

        let request = sut.aggregator.mostRecentlyActive?.requests.first
        XCTAssertNotNil(request)
        XCTAssertNil(request?.text, "Expected the text removed with capture off")
    }

    func test_apply_movesTheClockToALaterEvent() {
        let (sut, view, _) = makeSUT()

        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))
        sut.apply(makeEvent(makeSessionStarted("s2"), origin: notes, timestamp: nowMs + elevenMinutesMs))

        XCTAssertEqual(view.glyphs.last?.style, .ok, "Expected the first session idle at the later event's time")
        XCTAssertEqual(view.glyphs.last?.rows.count, 1)
    }

    func test_apply_tellsTheMenuBarOnlyWhenTheGlyphChanges() {
        let (sut, view, _) = makeSUT()

        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))
        sut.apply(makeEvent(makeRequestStarted("s1", "r1"), origin: notes, timestamp: nowMs + 1))

        XCTAssertEqual(view.glyphs.count, 1)
    }

    func test_consume_startsTheSourceAndAppliesItsEvents() async {
        let (sut, view, _) = makeSUT()
        let source = EventSourceSpy()

        sut.consume(source)
        source.send(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))

        let glyphs = await collect(1, from: view.displays)
        XCTAssertEqual(glyphs.map(\.style), [.ok])
        XCTAssertEqual(source.startCount, 1)
    }

    func test_consume_keepsTheSourceAliveAfterItHasStarted() async throws {
        let (sut, _, _) = makeSUT()
        weak var weakSource: EventSourceSpy?

        do {
            let source = EventSourceSpy()
            weakSource = source
            sut.consume(source)
            await assertEventually { source.startCount == 1 }
        }
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertNotNil(weakSource, "Expected the model to keep the source it consumes")
    }

    func test_tick_showsIdleOnceAnEndedSessionHasLingered() {
        let (sut, view, time) = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))
        sut.apply(makeEvent(.sessionEnded(.init(session: "s1")), origin: notes, timestamp: nowMs))

        time.advance(by: .seconds(7))
        sut.tick()
        XCTAssertEqual(view.glyphs.last?.style, .ok, "Expected the ended session still shown within 8 s")

        time.advance(by: .seconds(2))
        sut.tick()
        XCTAssertEqual(view.glyphs.last?.style, .idle)
    }

    func test_tick_showsIdleOnceASessionHasGoneIdle() {
        let (sut, view, time) = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))

        time.advance(by: .seconds(600))
        sut.tick()
        XCTAssertEqual(view.glyphs.last?.style, .ok, "Expected the session still active at exactly 10 minutes")

        time.advance(by: .seconds(1))
        sut.tick()
        XCTAssertEqual(view.glyphs.last?.style, .idle)
    }

    func test_tick_setsTheTimeBackFromALaterEvent() {
        let (sut, view, _) = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))
        sut.apply(makeEvent(makeSessionStarted("s2"), origin: notes, timestamp: nowMs + elevenMinutesMs))

        sut.tick()

        XCTAssertEqual(view.glyphs.last?.style, .several, "Expected the first session active again at the clock's time")
    }

    func test_tick_tellsTheMenuBarNothingWhenNothingChanged() {
        let (sut, view, time) = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))

        time.advance(by: .seconds(5))
        sut.tick()

        XCTAssertEqual(view.glyphs.count, 1)
    }

    func test_consume_keepsEachSourcesLatestHealth() async {
        let (sut, _, _) = makeSUT()
        let probe = EventSourceSpy(kind: .probe)
        let demo = EventSourceSpy(kind: .demo)

        sut.consume(probe)
        sut.consume(demo)
        probe.send(.running)
        probe.send(.reconnecting(attempt: 2))
        demo.send(.finished)

        let arrived = await eventually { sut.sourceHealth == [.probe: .reconnecting(attempt: 2), .demo: .finished] }
        XCTAssertTrue(arrived, "Got \(sut.sourceHealth)")
    }

    func test_consume_marksTheMenuBarWhileASourceOtherThanTheDemoHasAProblem() async {
        let problems: [SourceHealth] = [.reconnecting(attempt: 1), .degraded(.undecodableLines(count: 1, firstLine: 3)), .failed(.unreadableFile(name: "f", reason: "r"))]
        for problem in problems {
            let (sut, view, _) = makeSUT()
            let source = EventSourceSpy(kind: .probe)
            sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))

            sut.consume(source)
            source.send(problem)
            source.send(.running)

            let glyphs = await collect(3, from: view.displays)
            XCTAssertEqual(glyphs.map(\.sourceProblem), [false, true, false], "For \(problem)")
        }
    }

    func test_consume_neverMarksTheMenuBarForTheDemosProblems() async {
        let (sut, view, _) = makeSUT()
        let demo = EventSourceSpy(kind: .demo)
        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))

        sut.consume(demo)
        demo.send(.failed(.unreadableFile(name: "f", reason: "r")))

        let arrived = await eventually { sut.sourceHealth[.demo] != nil }
        XCTAssertTrue(arrived)
        XCTAssertEqual(view.glyphs.map(\.sourceProblem), [false])
    }

    func test_start_showsTheIdleGlyph() {
        let (sut, view, _) = makeSUT()

        sut.start()

        XCTAssertEqual(view.glyphs.map(\.style), [.idle])
        XCTAssertFalse(sut.isDemoRunning)
    }

    func test_start_startsTheDemoWhenAskedOnlyOnce() async {
        let demos = DemoFactorySpy()
        let (sut, view, _) = makeSUT(demos: demos)

        sut.start(demo: true)
        sut.start(demo: true)

        XCTAssertEqual(demos.made.count, 1)
        XCTAssertEqual(view.glyphs.count, 1)
        XCTAssertTrue(sut.isDemoRunning)
        let started = await eventually { demos.made.first?.startCount == 1 }
        XCTAssertTrue(started)
    }

    func test_startDemo_consumesANewDemo() async {
        let demos = DemoFactorySpy()
        let (sut, view, _) = makeSUT(demos: demos)

        sut.startDemo()
        demos.made.last?.send(makeEvent(makeSessionStarted("s1"), origin: notes, source: .demo, timestamp: nowMs))

        let glyphs = await collect(2, from: view.displays)
        XCTAssertEqual(glyphs.map(\.style), [.idle, .ok], "Expected the glyph shown when the demo starts, then its session")
        XCTAssertTrue(sut.isDemoRunning)
    }

    func test_startDemo_whileRunningStopsTheOldDemoAndRemovesItsSessionsFirst() async {
        let demos = DemoFactorySpy()
        let (sut, view, _) = makeSUT(demos: demos)
        sut.startDemo()
        let old = demos.made[0]
        old.send(makeEvent(makeSessionStarted("s1"), origin: notes, source: .demo, timestamp: nowMs))
        _ = await collect(1, from: view.displays)

        sut.startDemo()

        XCTAssertEqual(demos.made.count, 2)
        XCTAssertTrue(sut.aggregator.sessionsByRecentActivity.isEmpty)
        XCTAssertEqual(view.glyphs.last?.style, .idle)
        let stopped = await eventually { old.stopCount == 1 }
        XCTAssertTrue(stopped)
    }

    func test_stopDemo_stopsTheDemoClearsItsHealthAndRemovesTheSessionsOnlyItReported() async {
        let demos = DemoFactorySpy()
        let (sut, view, _) = makeSUT(demos: demos)
        sut.startDemo()
        let demo = demos.made[0]
        demo.send(.running)
        demo.send(makeEvent(makeSessionStarted("s1"), origin: notes, source: .demo, timestamp: nowMs))
        demo.send(makeEvent(makeSessionStarted("s2"), origin: notes, source: .demo, timestamp: nowMs))
        sut.apply(makeEvent(makeRequestStarted("s2", "r1"), origin: notes, source: .probe, timestamp: nowMs))
        let arrived = await eventually { sut.sourceHealth[.demo] != nil && sut.aggregator.sessionsByRecentActivity.count == 2 }
        XCTAssertTrue(arrived)

        sut.stopDemo()

        XCTAssertFalse(sut.isDemoRunning)
        XCTAssertNil(sut.sourceHealth[.demo])
        XCTAssertEqual(sut.aggregator.sessionsByRecentActivity.map(\.key.session), ["s2"])
        XCTAssertEqual(view.glyphs.last?.rows.count, 1)
        let stopped = await eventually { demo.stopCount == 1 }
        XCTAssertTrue(stopped)
    }

    func test_stopDemo_ignoresTheStoppedDemosLateEventsAndHealth() async {
        let demos = DemoFactorySpy()
        let (sut, _, _) = makeSUT(demos: demos)
        sut.startDemo()
        let demo = demos.made[0]
        sut.stopDemo()

        demo.send(makeEvent(makeSessionStarted("s1"), origin: notes, source: .demo, timestamp: nowMs))
        demo.send(.idle)
        let probe = EventSourceSpy(kind: .probe)
        sut.consume(probe)
        probe.send(.running)

        let probeArrived = await eventually { sut.sourceHealth[.probe] != nil }
        XCTAssertTrue(probeArrived)
        XCTAssertNil(sut.sourceHealth[.demo])
        XCTAssertTrue(sut.aggregator.sessionsByRecentActivity.isEmpty)
    }

    func test_stopDemo_stopsTheDemoOnlyOnceItHasStarted() async throws {
        let demos = DemoFactorySpy(holdsStart: true)
        let (sut, _, _) = makeSUT(demos: demos)
        sut.startDemo()
        let demo = demos.made[0]

        sut.stopDemo()
        try await Task.sleep(for: .milliseconds(50))
        demo.releaseStart()

        let bothCalled = await eventually { demo.calls.count == 2 }
        XCTAssertTrue(bothCalled)
        XCTAssertEqual(demo.calls, [.start, .stop])
    }

    func test_stopDemo_whenNoneIsRunningChangesNothing() {
        let (sut, view, _) = makeSUT()
        sut.start()

        sut.stopDemo()

        XCTAssertEqual(view.glyphs.count, 1)
        XCTAssertFalse(sut.isDemoRunning)
    }

    // MARK: - Helpers

    @MainActor
    private final class DemoFactorySpy {
        private(set) var made: [EventSourceSpy] = []
        private let holdsStart: Bool

        init(holdsStart: Bool = false) {
            self.holdsStart = holdsStart
        }

        func make() -> any EventSource {
            let demo = EventSourceSpy(kind: .demo, holdsStart: holdsStart)
            made.append(demo)
            return demo
        }
    }

    private let nowMs: Double = 1_800_000_000_000
    private let elevenMinutesMs: Double = 660_000
    private let notes = Event.Origin(pid: 4242, process: "Notes")

    private func makeSUT(demos: DemoFactorySpy = DemoFactorySpy(), file: StaticString = #filePath, line: UInt = #line) -> (sut: LiveModel, view: MenuBarGlyphViewSpy, time: TimeSpy) {
        let view = MenuBarGlyphViewSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let sut = LiveModel(menuBar: view, now: time.now, makeDemo: demos.make)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(view, file: file, line: line)
        return (sut, view, time)
    }
}

import BrimCore
import Foundation
import Synchronization
import Testing
@testable import BrimApp

@MainActor
struct TrackingTests {
    @Test("A source's events reach the sessions, the history and the menu bar")
    func sourceEventsReachEveryPart() async {
        let (sut, store, glyphs, _) = makeSUT()
        let source = SourceSpy()
        sut.consume(source)

        source.send(event(.sessionStarted(.init(session: "s1"))))

        #expect(await eventually { !store.inserted.isEmpty })
        #expect(sut.popoverState.sessions.screen.sessions.map(\.key.session) == ["s1"])
        #expect(glyphs.shown.last?.style == .ok)
        #expect(sut.popoverState.latency.count == 1)
    }

    @Test("A source's events are shown as the given storage policy allows")
    func sourceEventsFollowThePolicy() async {
        let (sut, _, _, _) = makeSUT(policy: StoragePolicy(captureText: true))
        let source = SourceSpy()
        sut.consume(source)

        source.send(event(.requestCompleted(.init(session: "s1", request: "r1", text: .init(prompt: "Hi")))))

        #expect(await eventually { sut.popoverState.sessions.screen.sessions.first?.requests.first?.text?.prompt == "Hi" })
    }

    @Test("Once the history captures text, later events are shown and stored with it")
    func followsTheHistorysCaptureSwitch() async throws {
        let store = StoreSpy()
        let history = EventHistory(store: store, now: { Date(timeIntervalSince1970: nowMs / 1000) })
        let sut = Tracking(menuBar: GlyphViewSpy(), history: history, names: NamesStoreStub(), storeFailed: { _ in })
        let source = SourceSpy()
        sut.consume(source)

        try await history.setCaptureText(true)
        source.send(event(.requestCompleted(.init(session: "s1", request: "r1", text: .init(prompt: "Hi")))))

        #expect(await eventually { sut.popoverState.sessions.screen.sessions.first?.requests.first?.text?.prompt == "Hi" })
        #expect(await eventually { store.inserted.map(\.payload) == [.requestCompleted(.init(session: "s1", request: "r1", text: .init(prompt: "Hi")))] })
    }

    @Test("While paused, a source's events are dropped and the menu bar shows the pause")
    func pauseDropsEvents() async throws {
        let (sut, store, glyphs, _) = makeSUT()
        let source = SourceSpy()
        sut.consume(source)

        sut.setPaused(true)
        source.send(event(.sessionStarted(.init(session: "s1"))))
        try await Task.sleep(for: .milliseconds(50))

        #expect(sut.popoverState.sessions.screen.sessions.isEmpty)
        #expect(store.inserted.isEmpty)
        #expect(glyphs.shown.last?.style == .paused)
    }

    @Test("A source's problem marks the menu bar and reaches the popover's state")
    func sourceProblemMarksTheMenuBar() async {
        let (sut, _, glyphs, _) = makeSUT()
        let source = SourceSpy()
        sut.consume(source)

        source.send(.reconnecting(attempt: 1))

        #expect(await eventually { glyphs.shown.last?.sourceProblem == true })
        #expect(sut.popoverState.sourceHealth == [.log: .reconnecting(attempt: 1)])
    }

    @Test("Restoring applies the stored events without saving them again, and keeps their counts")
    func restoreAppliesStoredEvents() async {
        let (sut, store, glyphs, _) = makeSUT()
        store.stored = StoredEvents(events: [event(.sessionStarted(.init(session: "s1")))], unreadable: 2)

        await sut.restore()

        #expect(sut.popoverState.sessions.screen.sessions.map(\.key.session) == ["s1"])
        #expect(sut.restored.events == 1)
        #expect(sut.restored.unreadable == 2)
        #expect(glyphs.shown.last?.style == .ok)
        #expect(store.deletedBefore == [nowMs - 7 * dayMs], "Expected seven days kept")
        #expect(store.inserted.isEmpty)
    }

    @Test("Launching restores the history, then consumes the sources it makes")
    func launchRestoresThenConsumesTheSources() async {
        let (sut, store, _, _) = makeSUT()
        store.stored = StoredEvents(events: [event(.sessionStarted(.init(session: "restored")))])
        let source = SourceSpy()

        await sut.launch(makeSources: { [source] })
        source.send(event(.sessionStarted(.init(session: "live"))))

        #expect(await eventually { Set(sut.popoverState.sessions.screen.sessions.map(\.key.session)) == ["restored", "live"] })
        #expect(await eventually { store.inserted.map(\.payload) == [.sessionStarted(.init(session: "live"))] })
    }

    @Test("Start loads the names saved in the last seven days")
    func startLoadsTheNames() {
        let kept = Session.Key(pid: 1, session: "kept")
        let dropped = Session.Key(pid: 1, session: "dropped")
        let names = NamesStoreStub()
        names.names.setName("Kept", for: kept, at: nowMs - 7 * dayMs)
        names.names.setName("Dropped", for: dropped, at: nowMs - 7 * dayMs - 1)
        let (sut, _, glyphs, _) = makeSUT(names: names)

        sut.start()

        #expect(sut.popover.name(for: kept) == "Kept")
        #expect(sut.popover.name(for: dropped) == nil)
        #expect(glyphs.shown.map(\.style) == [.idle])
    }

    @Test("Start keeps the names for as long as the history keeps events")
    func startKeepsTheNamesAsTheHistorysRetention() {
        let kept = Session.Key(pid: 1, session: "kept")
        let dropped = Session.Key(pid: 1, session: "dropped")
        let names = NamesStoreStub()
        names.names.setName("Kept", for: kept, at: nowMs - 3 * dayMs)
        names.names.setName("Dropped", for: dropped, at: nowMs - 3 * dayMs - 1)
        let history = EventHistory(store: StoreSpy(), retention: Retention(days: 3), now: { Date(timeIntervalSince1970: nowMs / 1000) })
        let sut = Tracking(menuBar: GlyphViewSpy(), history: history, names: names, now: { Date(timeIntervalSince1970: nowMs / 1000) }, storeFailed: { _ in })

        sut.start()

        #expect(sut.popover.name(for: kept) == "Kept")
        #expect(sut.popover.name(for: dropped) == nil)
    }

    @Test("A tick moves the time on, and applies retention once a day")
    func tickMovesTheTimeAndAppliesRetention() async {
        let (sut, store, glyphs, clock) = makeSUT()
        sut.apply(event(.sessionStarted(.init(session: "s1"))))

        clock.advance(by: 601)
        sut.tick()
        #expect(glyphs.shown.last?.style == .idle)
        #expect(store.deletedBefore.isEmpty)

        clock.advance(by: 86_400)
        sut.tick()
        #expect(await eventually { store.deletedBefore == [nowMs + 601_000 + dayMs - 7 * dayMs] })
    }

    @Test("Every change tells onChange")
    func everyChangeTellsOnChange() async {
        let (sut, _, _, _) = makeSUT()
        let source = SourceSpy()
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        var changes = 0
        sut.onChange = { changes += 1 }
        let steps: [(String, () -> Void)] = [
            ("start", { sut.start() }),
            ("apply", { sut.apply(event(.sessionStarted(.init(session: "s1")))) }),
            ("tick", { sut.tick() }),
            ("setPaused", { sut.setPaused(true) }),
            ("the popover", { sut.popover.showEndedSessions() }),
        ]
        for (name, step) in steps {
            let before = changes
            step()
            #expect(changes > before, "Expected \(name) to tell onChange")
        }

        sut.consume(source)
        source.send(.running)
        sut.watchSimulators(updates)
        monitor.yield([device("iPhone")])
        let before = changes
        #expect(await eventually { changes >= before + 2 }, "Expected a health and a simulator list to tell onChange")
    }

    @Test("A change ends an edit whose session is no longer shown alone")
    func aChangeEndsAStaleEdit() {
        let (sut, _, _, _) = makeSUT()
        let origin = Event.Origin(pid: 100)
        let log = Session.Key(processID: origin.processID, session: "LOG-S1")
        sut.apply(event(.requestStarted(.init(session: "LOG-S1", request: "LOG-R1")), origin: origin, source: .log, at: 1010))
        sut.popover.startRenaming(log)

        sut.apply(event(.requestStarted(.init(session: "PROBE-S1", request: "PROBE-R1")), origin: origin, source: .probe, at: 1000))

        #expect(sut.popover.navigation.renamingSession == nil, "Expected the edit ended once the log's session folded into the probe's")
    }

    @Test("Once let go, the tracking is released, with its sources and simulator watch")
    func releasedOnceLetGo() async {
        weak var weakTracking: Tracking?
        weak var weakSource: SourceSpy?
        do {
            let (sut, _, _, _) = makeSUT()
            let source = SourceSpy()
            let (updates, _) = AsyncStream<[SimulatorDevice]>.makeStream()
            sut.start()
            await sut.launch(makeSources: { [source] })
            sut.watchSimulators(updates)
            source.send(event(.sessionStarted(.init(session: "s1"))))
            sut.tick()
            _ = sut.popoverState
            (weakTracking, weakSource) = (sut, source)
        }

        #expect(await eventually { weakTracking == nil && weakSource == nil })
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let dayMs: Double = 86_400_000

    private func event(_ payload: Event.Payload, origin: Event.Origin = Event.Origin(pid: 4242, process: "Notes"), source: Event.SourceKind = .log, at timestamp: Double? = nil) -> Event {
        Event(timestamp: timestamp ?? nowMs, source: source, origin: origin, payload: payload)
    }

    private func makeSUT(names: NamesStoreStub? = nil, policy: StoragePolicy = StoragePolicy()) -> (Tracking, StoreSpy, GlyphViewSpy, Clock) {
        let names = names ?? NamesStoreStub()
        let clock = Clock(now: Date(timeIntervalSince1970: nowMs / 1000))
        let store = StoreSpy()
        let glyphs = GlyphViewSpy()
        let sut = Tracking(
            menuBar: glyphs, history: EventHistory(store: store, policy: policy, now: { clock.now }), names: names, now: { clock.now }, storeFailed: { _ in })
        return (sut, store, glyphs, clock)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(1)
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }

    private final class Clock: Sendable {
        private let date: Mutex<Date>

        init(now: Date) { date = Mutex(now) }

        var now: Date { date.withLock { $0 } }

        func advance(by seconds: TimeInterval) { date.withLock { $0.addTimeInterval(seconds) } }
    }

    private final class StoreSpy: EventStore, Sendable {
        private let state = Mutex<(stored: StoredEvents, inserted: [Event], deletedBefore: [Double])>((StoredEvents(events: []), [], []))

        var stored: StoredEvents {
            get { state.withLock { $0.stored } }
            set { state.withLock { $0.stored = newValue } }
        }
        var inserted: [Event] { state.withLock { $0.inserted } }
        var deletedBefore: [Double] { state.withLock { $0.deletedBefore } }

        func insert(_ events: [Event]) throws { state.withLock { $0.inserted += events } }
        func retrieve(since timestamp: Double) throws -> StoredEvents { stored }
        func deleteEvents(before timestamp: Double) throws { state.withLock { $0.deletedBefore.append(timestamp) } }
        func deleteAll() throws {}
        func removeCapturedText() throws -> Int { 0 }
    }

    private final class NamesStoreStub: SessionNamesStore {
        var names = SessionNames()

        func load() -> SessionNames { names }
        func save(_ names: SessionNames) { self.names = names }
    }

    private final class GlyphViewSpy: MenuBarGlyphView {
        private(set) var shown: [MenuBarGlyph] = []

        func display(_ glyph: MenuBarGlyph) { shown.append(glyph) }
    }

    private final class SourceSpy: EventSource {
        let kind = Event.SourceKind.log
        let events: AsyncStream<Event>
        let healthUpdates: AsyncStream<SourceHealth>
        private let eventContinuation: AsyncStream<Event>.Continuation
        private let healthContinuation: AsyncStream<SourceHealth>.Continuation

        init() {
            (events, eventContinuation) = AsyncStream.makeStream()
            (healthUpdates, healthContinuation) = AsyncStream.makeStream()
        }

        func start() async {}

        func send(_ event: Event) { eventContinuation.yield(event) }
        func send(_ health: SourceHealth) { healthContinuation.yield(health) }
    }
}

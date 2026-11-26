import Foundation

/// The app's live state: folds events from its sources into sessions, keeps the time, and tells the menu bar what to show.
@MainActor
public final class LiveModel {
    public private(set) var aggregator = SessionAggregator()
    /// Each source's latest health; no entry means the source is off.
    public private(set) var sourceHealth: [Event.SourceKind: SourceHealth] = [:]
    /// The events restored at launch, and the stored records that couldn't be read back.
    public private(set) var restored: (events: Int, unreadable: Int) = (0, 0)
    /// How many days stored events are kept.
    public var retentionDays = 7
    /// Told after every change to the model's state.
    public var onChange: (@MainActor () -> Void)?
    /// When the user paused; none while tracking.
    public private(set) var pausedAt: Date?
    /// How long live, stored events took from their timestamps to being applied.
    public private(set) var latency = LatencyStatistics()
    /// The simulators, as last listed.
    public private(set) var simulators: [SimulatorDevice] = []
    /// The session the popover shows on its own, kept while the popover is closed.
    public private(set) var selectedSession: Session.Key?
    /// Whether the popover lists today's ended sessions.
    public private(set) var isShowingEndedSessions = false
    /// Which shown sessions the overview lists, as chosen by a summary tile; `nil` lists them all.
    public private(set) var sessionFilter: SessionFilter?
    /// Being renamed, kept only while the screen shows it alone.
    private var renaming: Session.Key?

    private let menuBar: MenuBarGlyphView
    private let history: EventHistory?
    private let namesStore: (any SessionNamesStore)?
    private let storeFailed: @MainActor (any Error) -> Void
    /// Events waiting to be saved, in arrival order, and the task saving them one at a time.
    private let unsaved: AsyncStream<Event>.Continuation
    private let saver: Task<Void, Never>
    /// When retention last ran; the restore at launch runs it first.
    private var lastRetention: Date
    private let policy = StoragePolicy()
    private let now: () -> Date
    /// Decides where today starts, for the sessions that ended today.
    private let calendar: Calendar
    /// The model's time in milliseconds since 1970.
    private var nowMs: Double
    private let makeDemo: @MainActor () -> any EventSource
    private var shownGlyph: MenuBarGlyph?
    /// The names the user gave sessions.
    private var names = SessionNames()
    private var started = false
    private var restoreStarted = false
    private var demo: (any EventSource)?
    private var simulatorWatch: Task<Void, Never>?
    /// Each consumed source, kept alive here since nothing else need hold it, with its tasks: those reading its
    /// streams, and the one starting it.
    private var consumers: [ObjectIdentifier: (source: any EventSource, readers: [Task<Void, Never>], start: Task<Void, Never>)] = [:]

    /// A demo was started and not stopped since. It stays running after its replay ends, until stopping removes its sessions.
    public var isDemoRunning: Bool { demo != nil }

    /// - Parameters:
    ///   - history: keeps live events between launches; without one, nothing is kept.
    ///   - names: keeps the session names between launches; without one, they last until the app quits.
    ///   - makeDemo: makes a demo source each time the demo starts; by default, a replay of the bundled session.
    ///   - storeFailed: told of every failure to read or write the history. The model carries on without what failed.
    public init(
        menuBar: MenuBarGlyphView, history: EventHistory? = nil, names: (any SessionNamesStore)? = nil, now: @escaping () -> Date = Date.init, calendar: Calendar = .current,
        makeDemo: @escaping @MainActor () -> any EventSource = { DemoSource.bundled() },
        storeFailed: @escaping @MainActor (any Error) -> Void = { _ in }
    ) {
        self.menuBar = menuBar
        self.history = history
        namesStore = names
        self.storeFailed = storeFailed
        let (events, unsaved) = AsyncStream<Event>.makeStream()
        self.unsaved = unsaved
        saver = Task { [weak history] in
            for await event in events {
                do {
                    try await history?.save(event)
                } catch {
                    storeFailed(error)
                }
            }
        }
        self.now = now
        self.calendar = calendar
        self.makeDemo = makeDemo
        nowMs = now().millisecondsSince1970
        lastRetention = now()
    }

    isolated deinit {
        unsaved.finish()
        saver.cancel()
        simulatorWatch?.cancel()
        for consumer in consumers.values {
            consumer.readers.forEach { $0.cancel() }
            consumer.start.cancel()
        }
    }

    /// Loads the session names saved within the retention window, shows the menu bar's glyph, and starts the demo when
    /// asked. Only the first call does anything.
    public func start(demo: Bool = false) {
        guard !started else { return }
        started = true
        if let namesStore {
            names = namesStore.load()
            names.prune(before: now().millisecondsSince1970 - Double(retentionDays) * 86_400_000)
        }
        refresh()
        if demo { startDemo() }
    }

    /// Applies retention, then applies the history's last day of events without saving them again. The app calls it
    /// before starting any live source; only the first call does anything.
    public func restore() async {
        guard !restoreStarted, let history else { return }
        restoreStarted = true
        do {
            let stored = try await history.restore(retentionDays: retentionDays)
            // The history has already applied the storage policy.
            stored.events.forEach(fold)
            restored = (stored.events.count, stored.unreadable)
            refresh()
        } catch {
            storeFailed(error)
        }
    }

    /// Replays the demo from the beginning, replacing a running demo and its sessions.
    public func startDemo() {
        stopDemo()
        let demo = makeDemo()
        self.demo = demo
        consume(demo)
        refresh()
    }

    /// Stops the demo, forgets its health and removes the sessions only it reported.
    public func stopDemo() {
        guard let demo else { return }
        self.demo = nil
        // Stop reading first, so nothing the stopped demo sent can come back; stop it only once it has started.
        if let consumer = consumers.removeValue(forKey: ObjectIdentifier(demo)) {
            consumer.readers.forEach { $0.cancel() }
            Task {
                await consumer.start.value
                await demo.stop()
            }
        }
        sourceHealth[.demo] = nil
        aggregator.removeSessions { $0.sources == [.demo] }
        if let selectedSession, aggregator.session(selectedSession) == nil {
            self.selectedSession = nil
        }
        refresh()
    }

    public var isPaused: Bool { pausedAt != nil }

    /// While paused, every source's events are dropped, neither applied nor saved; health and the time still move on.
    public func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        pausedAt = paused ? now() : nil
        refresh()
    }

    /// Applies an event that passes the storage policy, moving the time on when the event is later.
    public func apply(_ event: Event) {
        guard let event = policy.storable(event) else { return }
        fold(event)
        refresh()
    }

    private func fold(_ event: Event) {
        _ = aggregator.apply(event)
        nowMs = max(nowMs, event.timestamp)
    }

    /// Sets the model's time to the clock's, even back from a later event's, so sessions go idle and ended ones stop lingering,
    /// and applies retention once a day. The app calls it every 5 seconds.
    public func tick() {
        let date = now()
        nowMs = date.millisecondsSince1970
        refresh()
        if date.timeIntervalSince(lastRetention) >= 86_400 {
            lastRetention = date
            applyRetention()
        }
    }

    private func applyRetention() {
        guard let history else { return }
        let days = retentionDays
        Task {
            do {
                try await history.applyRetention(days: days)
            } catch {
                storeFailed(error)
            }
        }
    }

    /// Applies and saves the source's events and keeps its health as they arrive, and starts it. The history never keeps the demo's.
    /// Reading stops when the task is cancelled; a stream still hands over what it buffered, so each value checks first.
    public func consume(_ source: any EventSource) {
        let (kind, events, healthUpdates) = (source.kind, source.events, source.healthUpdates)
        let readers = [
            Task { [weak self] in
                for await event in events {
                    guard !Task.isCancelled else { return }
                    self?.receive(event, from: kind)
                }
            },
            Task { [weak self] in
                for await health in healthUpdates {
                    guard !Task.isCancelled else { return }
                    self?.sourceHealth[kind] = health
                    self?.refresh()
                }
            },
        ]
        consumers[ObjectIdentifier(source)] = (source, readers, Task { await source.start() })
    }

    /// Applies, saves and times a live event, or drops it while paused. The demo's events aren't timed.
    private func receive(_ event: Event, from kind: Event.SourceKind) {
        guard !isPaused else { return }
        if kind != .demo, policy.storable(event) != nil {
            latency.add(now().millisecondsSince1970 - event.timestamp)
        }
        apply(event)
        unsaved.yield(event)
    }

    /// Keeps the list each update gives; a failed poll leaves the last one. Replaces any updates watched before.
    public func watchSimulators(_ updates: AsyncStream<SimulatorMonitor.Update>) {
        simulatorWatch?.cancel()
        simulatorWatch = Task { [weak self] in
            for await update in updates {
                guard !Task.isCancelled else { return }
                if case let .success(devices) = update {
                    self?.simulators = devices
                    self?.refresh()
                }
            }
        }
    }

    /// The name the user gave the session, or a copy of it folded into it.
    public func name(for key: Session.Key) -> String? {
        names.name(for: key, mergedKeys: aggregator.mergedKeys(into: key))
    }

    /// Names the session, trimmed and cut to the longest kept, replacing any name given to a copy folded into it; a
    /// blank name clears it. Saves the names.
    public func rename(_ key: Session.Key, to name: String) {
        let key = aggregator.session(key)?.key ?? key
        for merged in aggregator.mergedKeys(into: key) {
            names.setName("", for: merged, at: nowMs)
        }
        names.setName(name, for: key, at: nowMs)
        namesStore?.save(names)
        // An edit open over the name ends, rather than saving a draft of the name it replaced.
        if renaming == key {
            renaming = nil
        }
        refresh()
    }

    /// The model's time in milliseconds since 1970: the clock's at the last tick, or a later event's.
    public var time: Double { nowMs }

    /// What the popover shows at the model's time; only the user changes screens.
    public var screen: PopoverScreen {
        let startOfDay = calendar.startOfDay(for: Date(timeIntervalSince1970: nowMs / 1000)).millisecondsSince1970
        return PopoverScreen(
            aggregator: aggregator, selected: selectedSession, showingEnded: isShowingEndedSessions, now: nowMs, startOfDay: startOfDay)
    }

    public func select(_ key: Session.Key) {
        selectedSession = key
        refresh()
    }

    /// Lists only the shown sessions `filter` keeps on the overview, or every one when `nil`.
    public func filter(_ filter: SessionFilter?) {
        guard filter != sessionFilter else { return }
        sessionFilter = filter
        refresh()
    }

    public func showEndedSessions() {
        isShowingEndedSessions = true
        refresh()
    }

    /// The session whose title is being edited: the one the screen shows alone.
    public var renamingSession: Session.Key? {
        guard let renaming, focusedSession(on: screen) == renaming else { return nil }
        return renaming
    }

    /// Edits the session's title where the screen shows it alone, or opens it already editing.
    public func startRenaming(_ key: Session.Key) {
        let key = aggregator.session(key)?.key ?? key
        if focusedSession(on: screen) != key {
            selectedSession = key
        }
        renaming = key
        refresh()
    }

    /// Names the session being renamed, a blank name restoring its default title, and stops editing.
    public func commitRenaming(to name: String) {
        guard let key = renamingSession else { return }
        renaming = nil
        rename(key, to: name)
    }

    public func cancelRenaming() {
        guard renaming != nil else { return }
        renaming = nil
        refresh()
    }

    /// Leaves a shown session for the screen it was opened from, or the ended sessions for the live screen; on the
    /// live screen there is nowhere to go back to.
    /// - Returns: whether it went back.
    @discardableResult
    public func goBack() -> Bool {
        let screen = screen
        selectedSession = nil
        switch screen {
        case .session: break
        case .ended: isShowingEndedSessions = false
        case .live: return false
        }
        refresh()
        return true
    }

    private func focusedSession(on screen: PopoverScreen) -> Session.Key? {
        switch screen {
        case let .session(session, _): session.key
        case .live, .ended: nil
        }
    }

    /// A source other than the demo is reconnecting, degraded or failed.
    private var hasSourceProblem: Bool {
        sourceHealth.contains { kind, health in
            switch health {
            case .reconnecting, .degraded, .failed: kind != .demo
            case .idle, .running, .finished: false
            }
        }
    }

    /// Shows the glyph when it changed, and tells the observer. An edit ends once its session is no longer shown alone.
    private func refresh() {
        if renaming != nil, renamingSession == nil {
            renaming = nil
        }
        let glyph = MenuBarGlyph(
            sessions: aggregator.shownSessions(now: nowMs), budget: .default, isPaused: isPaused, sourceProblem: hasSourceProblem)
        if glyph != shownGlyph {
            shownGlyph = glyph
            menuBar.display(glyph)
        }
        onChange?()
    }
}

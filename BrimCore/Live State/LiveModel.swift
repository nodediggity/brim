import Foundation

/// The app's live state: folds events from its sources into sessions, keeps the time, and tells the menu bar what to show.
@MainActor
public final class LiveModel {
    public private(set) var aggregator = SessionAggregator()
    /// Each source's latest health; no entry means the source is off.
    public var sourceHealth: [Event.SourceKind: SourceHealth] { intake.sourceHealth }
    /// The events restored at launch, and the stored records that couldn't be read back.
    public private(set) var restored: (events: Int, unreadable: Int) = (0, 0)
    /// How many days stored events are kept.
    public var retentionDays = 7
    /// Told after every change to the model's state.
    public var onChange: (@MainActor () -> Void)?
    /// When the user paused; none while tracking.
    public private(set) var pausedAt: Date?
    /// How long live, stored events took from their timestamps to arriving.
    public var latency: LatencyStatistics { intake.latency }
    /// The simulators, as last listed.
    public private(set) var simulators: [SimulatorDevice] = []
    /// Where the user has taken the popover.
    private var navigation = PopoverNavigation()
    /// The session the popover shows on its own, kept while the popover is closed.
    public var selectedSession: Session.Key? { navigation.selectedSession }
    /// Whether the popover lists today's ended sessions.
    public var isShowingEndedSessions: Bool { navigation.isShowingEndedSessions }
    /// Which shown sessions the overview lists, as chosen by a summary tile; `nil` lists them all.
    public var sessionFilter: SessionFilter? { navigation.sessionFilter }
    /// The session whose title is being edited: the one the screen shows alone.
    public var renamingSession: Session.Key? { navigation.renamingSession }

    private let menuBar: MenuBarPresenter
    private let naming: SessionNaming
    private let recorder: EventRecorder
    private let policy = StoragePolicy()
    private let now: () -> Date
    /// Decides where today starts, for the sessions that ended today.
    private let calendar: Calendar
    /// The model's time in milliseconds since 1970.
    private var nowMs: Double
    private var started = false
    private var simulatorWatch: Task<Void, Never>?
    private lazy var intake = EventIntake(
        now: now, isPaused: { [weak self] in self?.isPaused ?? false },
        apply: { [weak self] in
            self?.fold($0)
            self?.refresh()
        },
        record: { [weak recorder] in recorder?.save($0) }, healthChanged: { [weak self] in self?.refresh() })

    /// - Parameters:
    ///   - history: keeps live events between launches; without one, nothing is kept.
    ///   - names: keeps the session names between launches; without one, they last until the app quits.
    ///   - storeFailed: told of every failure to read or write the history. The model carries on without what failed.
    public init(
        menuBar: MenuBarGlyphView, history: EventHistory? = nil, names: (any SessionNamesStore)? = nil, now: @escaping () -> Date = Date.init, calendar: Calendar = .current,
        storeFailed: @escaping @MainActor (any Error) -> Void = { _ in }
    ) {
        self.menuBar = MenuBarPresenter(view: menuBar)
        naming = SessionNaming(store: names)
        recorder = EventRecorder(history: history, now: now, failed: storeFailed)
        self.now = now
        self.calendar = calendar
        nowMs = now().millisecondsSince1970
    }

    isolated deinit {
        simulatorWatch?.cancel()
    }

    /// Loads the session names saved within the retention window and shows the menu bar's glyph. Only the first call
    /// does anything.
    public func start() {
        guard !started else { return }
        started = true
        naming.load(since: Retention.cutoff(days: retentionDays, before: now()))
        refresh()
    }

    /// Applies retention, then applies the history's last day of events without saving them again. The app calls it
    /// before starting any live source; only the first call does anything.
    public func restore() async {
        guard let stored = await recorder.restore(retentionDays: retentionDays) else { return }
        // The history has already applied the storage policy.
        stored.events.forEach(fold)
        restored = (stored.events.count, stored.unreadable)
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
        nowMs = now().millisecondsSince1970
        refresh()
        recorder.applyRetentionIfDue(days: retentionDays)
    }

    /// Applies and saves the source's events and keeps its health as they arrive, and starts it.
    public func consume(_ source: any EventSource) {
        intake.consume(source)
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
        naming.name(for: key, mergedKeys: aggregator.mergedKeys(into: key))
    }

    /// Names the session, trimmed and cut to the longest kept, replacing any name given to a copy folded into it; a
    /// blank name clears it. Saves the names.
    public func rename(_ key: Session.Key, to name: String) {
        let key = aggregator.session(key)?.key ?? key
        naming.rename(key, mergedKeys: aggregator.mergedKeys(into: key), to: name, at: nowMs)
        navigation.nameChanged(for: key)
        refresh()
    }

    /// The model's time in milliseconds since 1970: the clock's at the last tick, or a later event's.
    public var time: Double { nowMs }

    /// What the popover shows at the model's time; only the user changes screens.
    public var screen: PopoverScreen {
        let startOfDay = calendar.startOfDay(for: Date(timeIntervalSince1970: nowMs / 1000)).millisecondsSince1970
        return navigation.screen(of: aggregator, now: nowMs, startOfDay: startOfDay)
    }

    public func select(_ key: Session.Key) {
        navigation.select(key)
        refresh()
    }

    /// Lists only the shown sessions `filter` keeps on the overview, or every one when `nil`.
    public func filter(_ filter: SessionFilter?) {
        guard navigation.filter(filter) else { return }
        refresh()
    }

    public func showEndedSessions() {
        navigation.showEndedSessions()
        refresh()
    }

    /// Edits the session's title where the screen shows it alone, or opens it already editing.
    public func startRenaming(_ key: Session.Key) {
        navigation.startRenaming(aggregator.session(key)?.key ?? key)
        refresh()
    }

    /// Names the session being renamed, a blank name restoring its default title, and stops editing.
    public func commitRenaming(to name: String) {
        guard let key = navigation.stopRenaming() else { return }
        rename(key, to: name)
    }

    public func cancelRenaming() {
        guard navigation.stopRenaming() != nil else { return }
        refresh()
    }

    /// - Returns: whether it went back.
    @discardableResult
    public func goBack() -> Bool {
        guard navigation.goBack(from: screen) else { return false }
        refresh()
        return true
    }

    /// Presents the menu bar and tells the observer.
    private func refresh() {
        navigation.endRenaming(unlessShowing: screen)
        menuBar.present(sessions: aggregator.shownSessions(now: nowMs), isPaused: isPaused, sourceHealth: sourceHealth)
        onChange?()
    }
}

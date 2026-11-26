import BrimCore
import Foundation

@MainActor
final class Tracking {
    private(set) lazy var popover = PopoverModel(tracker: tracker, naming: naming, calendar: calendar) { [weak self] in self?.present() }
    var onChange: (@MainActor () -> Void)?

    private let tracker: SessionTracker
    private let recorder: EventRecorder
    private lazy var simulators = SimulatorList { [weak self] in self?.changed() }
    private lazy var intake = EventIntake(
        policy: policy, now: now, apply: { [weak self] in self?.apply($0) },
        record: { [weak recorder] in recorder?.save($0) }, healthChanged: { [weak self] in self?.changed() })
    private let naming: SessionNaming
    private let menuBar: MenuBarPresenter
    private let now: () -> Date
    private let calendar: Calendar
    private let policy: StoragePolicy

    init(
        menuBar: any MenuBarGlyphView, history: any EventArchive, names: any SessionNamesStore, policy: StoragePolicy = StoragePolicy(),
        budget: ContextBudget = .default, now: @escaping () -> Date = Date.init, calendar: Calendar = .current,
        storeFailed: @escaping @MainActor (any Error) -> Void
    ) {
        tracker = SessionTracker(now: now)
        recorder = EventRecorder(history: history, now: now, failed: storeFailed)
        naming = SessionNaming(store: names)
        self.menuBar = MenuBarPresenter(view: menuBar, budget: budget)
        self.policy = policy
        self.now = now
        self.calendar = calendar
    }

    var restored: (events: Int, unreadable: Int) { recorder.restored }

    var popoverState: PopoverState {
        PopoverState(
            sessions: popover.sessions, pausedAt: intake.pausedAt, sourceHealth: intake.sourceHealth, latency: intake.latency,
            simulators: simulators.devices)
    }

    func start() {
        naming.load(since: Retention.cutoff(days: Retention.days, before: now()))
        changed()
    }

    /// Restores the history before any source starts, so restored events are never saved again.
    func launch(makeSources: @MainActor () -> [any EventSource]) async {
        await restore()
        makeSources().forEach(consume)
    }

    func restore() async {
        guard let stored = await recorder.restore(retentionDays: Retention.days) else { return }
        stored.events.forEach(tracker.apply)
        changed()
    }

    func consume(_ source: any EventSource) {
        intake.consume(source)
    }

    func watchSimulators(_ updates: AsyncStream<SimulatorMonitor.Update>) {
        simulators.watch(updates)
    }

    func tick() {
        tracker.tick()
        changed()
        recorder.applyRetentionIfDue(days: Retention.days)
    }

    func setPaused(_ paused: Bool) {
        guard intake.setPaused(paused) else { return }
        changed()
    }

    func togglePause() {
        setPaused(!intake.isPaused)
    }

    func apply(_ event: Event) {
        tracker.apply(event)
        changed()
    }

    private func changed() {
        popover.sessionsChanged()
        present()
    }

    private func present() {
        menuBar.present(sessions: tracker.shownSessions, isPaused: intake.isPaused, sourceHealth: intake.sourceHealth)
        onChange?()
    }
}

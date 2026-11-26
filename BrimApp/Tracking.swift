import BrimCore
import Foundation

@MainActor
final class Tracking {
    let tracker: SessionTracker
    let recorder: EventRecorder
    private(set) lazy var popover = PopoverModel(tracker: tracker, naming: naming, calendar: calendar) { [weak self] in self?.changed() }
    private(set) lazy var simulators = SimulatorList { [weak self] in self?.changed() }
    private(set) lazy var intake = EventIntake(
        policy: policy, now: now, apply: { [weak self] in self?.apply($0) },
        record: { [weak recorder] in recorder?.save($0) }, healthChanged: { [weak self] in self?.changed() })
    var onChange: (@MainActor () -> Void)?

    private let naming: SessionNaming
    private let menuBar: MenuBarPresenter
    private let now: () -> Date
    private let calendar: Calendar
    private let retentionDays = 7
    private let policy: StoragePolicy

    init(
        menuBar: any MenuBarGlyphView, history: EventHistory?, names: (any SessionNamesStore)?, policy: StoragePolicy = StoragePolicy(),
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .current, storeFailed: @escaping @MainActor (any Error) -> Void
    ) {
        tracker = SessionTracker(now: now)
        recorder = EventRecorder(history: history, now: now, failed: storeFailed)
        naming = SessionNaming(store: names)
        self.menuBar = MenuBarPresenter(view: menuBar)
        self.policy = policy
        self.now = now
        self.calendar = calendar
    }

    var isPaused: Bool { intake.isPaused }

    var popoverState: PopoverState {
        popover.state(pausedAt: intake.pausedAt, sourceHealth: intake.sourceHealth, latency: intake.latency, simulators: simulators.devices)
    }

    func start() {
        naming.load(since: Retention.cutoff(days: retentionDays, before: now()))
        changed()
    }

    /// Runs before any source starts, so restored events are never saved again.
    func restore() async {
        guard let stored = await recorder.restore(retentionDays: retentionDays) else { return }
        stored.events.forEach(tracker.apply)
        changed()
    }

    func tick() {
        tracker.tick()
        changed()
        recorder.applyRetentionIfDue(days: retentionDays)
    }

    func setPaused(_ paused: Bool) {
        guard intake.setPaused(paused) else { return }
        changed()
    }

    func apply(_ event: Event) {
        tracker.apply(event)
        changed()
    }

    private func changed() {
        popover.sessionsChanged()
        menuBar.present(sessions: tracker.shownSessions, isPaused: intake.isPaused, sourceHealth: intake.sourceHealth)
        onChange?()
    }
}

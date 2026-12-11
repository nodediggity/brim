/// Which session the inspector shows, whether the popover has grown to show it, and its view.
@MainActor
public final class InspectorModel {
    private let tracker: SessionTracker
    private let store: any InspectorViewStore
    private let changed: @MainActor () -> Void
    /// The session's own key, never a folded copy's.
    public private(set) var inspectedKey: Session.Key?
    public private(set) var isInPopover = false
    public private(set) var view: InspectorView

    public init(tracker: SessionTracker, store: any InspectorViewStore, changed: @escaping @MainActor () -> Void) {
        self.tracker = tracker
        self.store = store
        self.changed = changed
        view = store.load()
    }

    /// Found again each time, so a session folded while inspected stays inspected.
    public var session: Session? { inspectedKey.flatMap(tracker.aggregator.session) }

    public var canOpen: Bool { !tracker.aggregator.sessionsByRecentActivity.isEmpty }

    /// The picked session, else the most recently active one, which is the one driving the menu bar whenever one does.
    public func session(preferring key: Session.Key?) -> Session? {
        key.flatMap(tracker.aggregator.session) ?? tracker.aggregator.sessionsByRecentActivity.first
    }

    /// Grows the popover on ``session(preferring:)``.
    public func open(preferring key: Session.Key?) {
        guard let session = session(preferring: key) else { return }
        inspectedKey = session.key
        isInPopover = true
        changed()
    }

    public func moveToWindow() {
        leavePopover()
    }

    public func closePane() {
        leavePopover()
    }

    public func setView(_ view: InspectorView) {
        guard view != self.view else { return }
        self.view = view
        store.save(view)
        changed()
    }

    /// Returns the popover to its own size once the session is gone. Whoever changed the sessions tells of the change.
    public func sessionsChanged() {
        if isInPopover, session == nil { isInPopover = false }
    }

    private func leavePopover() {
        isInPopover = false
        changed()
    }
}

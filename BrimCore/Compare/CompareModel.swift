/// The two runs Compare shows: A the baseline, B the change.
@MainActor
public final class CompareModel {
    private let tracker: SessionTracker
    private let changed: @MainActor () -> Void
    private var keyA: Session.Key?
    private var keyB: Session.Key?
    public private(set) var isInPopover = false

    public init(tracker: SessionTracker, changed: @escaping @MainActor () -> Void) {
        self.tracker = tracker
        self.changed = changed
    }

    /// Found again each time, so a run folded while chosen stays chosen, and a gone one is none.
    public var a: Session? { keyA.flatMap(tracker.aggregator.session) }
    public var b: Session? { keyB.flatMap(tracker.aggregator.session) }

    /// The sessions with a request that has a token total, most recently active first.
    public var comparableSessions: [Session] {
        tracker.aggregator.sessionsByRecentActivity.filter { $0.requests.contains { $0.usage?.effectiveTotal != nil } }
    }

    public var canOpen: Bool { comparableSessions.count >= 2 }

    /// B becomes the given session, else stays, else is the most recently active run, even one without counts when
    /// asked for. A stays unless it's empty, gone or B; then it's the latest run started before B, of B's app if
    /// there is one, else the most recently active other run.
    public func choose(b key: Session.Key?) {
        if pick(b: key) { changed() }
    }

    /// Chooses the runs as `choose(b:)` does and grows the popover into Compare, once there are two runs to compare.
    public func open(preferring key: Session.Key?) {
        guard canOpen else { return }
        pick(b: key)
        isInPopover = true
        changed()
    }

    public func moveToWindow() {
        closePane()
    }

    public func closePane() {
        guard isInPopover else { return }
        isInPopover = false
        changed()
    }

    public func setA(_ key: Session.Key) {
        update(a: key, b: keyB)
    }

    public func setB(_ key: Session.Key) {
        update(a: keyA, b: key)
    }

    public func swap() {
        update(a: keyB, b: keyA)
    }

    /// Whether a run changed.
    @discardableResult
    private func pick(b key: Session.Key?) -> Bool {
        let comparable = comparableSessions
        guard let b = key.flatMap(tracker.aggregator.session) ?? self.b ?? comparable.first else { return false }
        var a = self.a
        if a == nil || a?.key == b.key {
            let others = comparable.filter { $0.key != b.key }
            let before = others.filter { $0.startedAt < b.startedAt }.sorted { $0.startedAt > $1.startedAt }
            a = before.first { $0.appName == b.appName } ?? before.first ?? others.first
        }
        return set(a: a?.key, b: b.key)
    }

    private func update(a: Session.Key?, b: Session.Key?) {
        if set(a: a, b: b) { changed() }
    }

    private func set(a: Session.Key?, b: Session.Key?) -> Bool {
        guard a != keyA || b != keyB else { return false }
        keyA = a
        keyB = b
        return true
    }
}

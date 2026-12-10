/// The two runs Compare shows: A the baseline, B the change.
@MainActor
public final class CompareModel {
    private let tracker: SessionTracker
    private let changed: @MainActor () -> Void
    private var keyA: Session.Key?
    private var keyB: Session.Key?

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
    /// there is one, else any other run.
    public func choose(b key: Session.Key?) {
        let comparable = comparableSessions
        guard let b = key.flatMap(tracker.aggregator.session) ?? self.b ?? comparable.first else { return }
        var a = self.a
        if a == nil || a?.key == b.key {
            let others = comparable.filter { $0.key != b.key }
            let before = others.filter { $0.startedAt < b.startedAt }
            a = before.first { $0.appName == b.appName } ?? before.first ?? others.first
        }
        update(a: a?.key, b: b.key)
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

    private func update(a: Session.Key?, b: Session.Key?) {
        guard a != keyA || b != keyB else { return }
        keyA = a
        keyB = b
        changed()
    }
}

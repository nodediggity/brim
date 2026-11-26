/// Which notification is due after a session changed: when it reaches the critical level or runs out of context,
/// at most once per session for each, and only as the level rises.
public struct ThresholdAlerts: Sendable {
    public enum Kind: Sendable, Hashable, CaseIterable {
        case critical
        case exceeded

        /// The level from which a session has reached it.
        var level: ContextBudget.Level {
            switch self {
            case .critical: .critical
            case .exceeded: .exceeded
            }
        }
    }

    public struct Alert: Sendable, Hashable {
        public var session: Session.Key
        public var kind: Kind
        /// The session's newest context measurement, so its tokens keep their exactness.
        public var contextMeasurement: Session.ContextMeasurement?
        public var contextSize: Int?
        /// For an overflow, the token count the framework reported it needed.
        public var needed: Int?

        public init(session: Session.Key, kind: Kind, contextMeasurement: Session.ContextMeasurement?, contextSize: Int?, needed: Int?) {
            self.session = session
            self.kind = kind
            self.contextMeasurement = contextMeasurement
            self.contextSize = contextSize
            self.needed = needed
        }

        public var fill: Double? {
            ContextBudget.fill(tokens: contextMeasurement?.tokens, contextSize: contextSize)
        }
    }

    /// The kinds each session has reached, so none alerts twice.
    private var notified: [Session.Key: Set<Kind>] = [:]

    public init() {}

    /// Marks what the session has already reached as notified, without alerting: for history restored at launch.
    public mutating func acknowledge(_ session: Session, budget: ContextBudget) {
        let reached = Self.reached(budget.level(for: session))
        guard !reached.isEmpty else { return }
        notified[session.key, default: []].formUnion(reached)
    }

    /// The alert for the most severe kind the session has newly reached, if any.
    /// Everything it reached counts as notified, so a session that overflows straight past critical alerts once.
    /// `foldedKeys` are the keys of the sessions folded into it: what they reached moves to it, so a fold never alerts twice.
    public mutating func check(_ session: Session, foldedKeys: [Session.Key] = [], budget: ContextBudget) -> Alert? {
        var seen = notified.removeValue(forKey: session.key) ?? []
        for key in foldedKeys {
            seen.formUnion(notified.removeValue(forKey: key) ?? [])
        }
        let reached = Self.reached(budget.level(for: session))
        let notifiedKinds = seen.union(reached)
        if !notifiedKinds.isEmpty {
            notified[session.key] = notifiedKinds
        }
        guard let kind = reached.subtracting(seen).max(by: { $0.level < $1.level }) else { return nil }
        return Alert(
            session: session.key,
            kind: kind,
            contextMeasurement: session.contextMeasurement,
            contextSize: session.contextSize,
            needed: session.overflow?.tokenCount)
    }

    /// Forgets the sessions not in `keys`, so a key that comes back alerts again.
    public mutating func retain(only keys: Set<Session.Key>) {
        notified = notified.filter { keys.contains($0.key) }
    }

    private static func reached(_ level: ContextBudget.Level) -> Set<Kind> {
        Set(Kind.allCases.filter { $0.level <= level })
    }
}

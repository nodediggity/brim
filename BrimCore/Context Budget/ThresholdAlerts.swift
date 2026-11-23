/// Which notification is due after a session changed: when it reaches the critical level or runs out of context,
/// at most once per session for each, and only as the level rises.
public struct ThresholdAlerts: Sendable {
    public enum Kind: Sendable, Hashable {
        case critical
        case exceeded
    }

    public struct Alert: Sendable, Hashable {
        public var session: Session.Key
        public var kind: Kind
        public var fill: Double?
        /// The session's newest context measurement, so its tokens keep their exactness.
        public var context: Session.Context?
        /// The overflow's context size, else the session's.
        public var contextSize: Int?
        /// For an overflow, the token count the framework reported it needed.
        public var needed: Int?

        public init(session: Session.Key, kind: Kind, fill: Double?, context: Session.Context?, contextSize: Int?, needed: Int?) {
            self.session = session
            self.kind = kind
            self.fill = fill
            self.context = context
            self.contextSize = contextSize
            self.needed = needed
        }
    }

    /// The kinds each session has reached, so none alerts twice.
    private var notified: [Session.Key: Set<Kind>] = [:]

    public init() {}

    /// Marks what the session has already reached as notified, without alerting: for history restored at launch.
    public mutating func acknowledge(_ session: Session, budget: ContextBudget) {
        notified[session.key, default: []].formUnion(Self.reached(budget.level(for: session)))
    }

    /// The alert for the most severe kind the session has newly reached, if any.
    /// Everything it reached counts as notified, so a session that overflows straight past critical alerts once.
    /// `mergedKeys` are the keys of the sessions folded into it: what they reached moves to it, so a fold never alerts twice.
    public mutating func check(_ session: Session, mergedKeys: [Session.Key] = [], budget: ContextBudget) -> Alert? {
        var seen = notified[session.key, default: []]
        for key in mergedKeys {
            seen.formUnion(notified.removeValue(forKey: key) ?? [])
        }
        let reached = Self.reached(budget.level(for: session))
        notified[session.key] = seen.union(reached)
        guard let kind = [Kind.exceeded, .critical].first(where: { reached.contains($0) && !seen.contains($0) }) else { return nil }
        return Alert(
            session: session.key,
            kind: kind,
            fill: ContextBudget.fill(for: session),
            context: session.context,
            contextSize: session.overflow?.contextSize ?? session.contextSize,
            needed: session.overflow?.tokenCount)
    }

    /// Forgets the sessions not in `keys`, so a key that comes back alerts again.
    public mutating func retain(only keys: Set<Session.Key>) {
        notified = notified.filter { keys.contains($0.key) }
    }

    private static func reached(_ level: ContextBudget.Level) -> Set<Kind> {
        switch level {
        case .exceeded: [.critical, .exceeded]
        case .critical: [.critical]
        case .unknown, .ok, .warning: []
        }
    }
}

/// Folds events, one at a time in arrival order, into sessions.
/// The caller runs the storage policy first.
public struct SessionAggregator: Sendable {
    private var sessions: [Session.Key: Session] = [:]
    /// When the event that set or matched each session's `lastActivity` arrived, counted in events applied, to break ties in it.
    private var arrivals: [Session.Key: Int] = [:]
    private var arrivalCount = 0

    public init() {}

    /// Applies one event, and returns the key of the session it changed, or `nil` when it changed none.
    public mutating func apply(_ event: Event) -> Session.Key? {
        guard let key = targetKey(for: event) else { return nil }

        let lastActivity = sessions[key]?.lastActivity ?? event.timestamp
        sessions[key, default: Session(key: key, isImplicit: true, startedAt: event.timestamp, lastActivity: event.timestamp)].apply(event)
        arrivalCount += 1
        if event.timestamp >= lastActivity {
            arrivals[key] = arrivalCount
        }
        return key
    }

    public func session(_ key: Session.Key) -> Session? {
        sessions[key]
    }

    /// The event's session. An overflow that names no session goes to the most recently active session of its process,
    /// or to that process's implicit session when it has none.
    private func targetKey(for event: Event) -> Session.Key? {
        if let sessionID = event.sessionID {
            return Session.Key(origin: event.origin, session: sessionID)
        }
        guard case .contextExceeded = event.payload else { return nil }

        return mostRecentlyActiveSession(of: event.origin)
            ?? Session.Key(origin: event.origin, session: SessionID(rawValue: "\(event.origin.pid)-implicit"))
    }

    /// Of the sessions of the origin's process, the one with the latest activity; on a tie, the one whose latest activity arrived last.
    private func mostRecentlyActiveSession(of origin: Event.Origin) -> Session.Key? {
        sessions.values
            .filter { $0.key.udid == origin.udid && $0.key.pid == origin.pid }
            .max { ($0.lastActivity, arrivals[$0.key] ?? 0) < ($1.lastActivity, arrivals[$1.key] ?? 0) }?
            .key
    }
}

/// Folds events, one at a time in arrival order, into sessions.
/// The caller runs the storage policy first.
public struct SessionAggregator: Sendable {
    private struct Entry: Sendable {
        var session: Session
        /// When the event that set or matched the session's `lastActivity` arrived, counted in events applied, to break ties in it.
        var arrival: Int

        mutating func apply(_ event: Event, arrival: Int) {
            if event.timestamp >= session.lastActivity {
                self.arrival = arrival
            }
            session.apply(event)
        }
    }

    private var entries: [Session.Key: Entry] = [:]
    private var arrivalCount = 0

    public init() {}

    /// Applies one event, and returns the key of the session it changed, or `nil` when it changed none.
    public mutating func apply(_ event: Event) -> Session.Key? {
        guard let key = targetKey(for: event) else { return nil }

        arrivalCount += 1
        let session = Session(key: key, isImplicit: true, startedAt: event.timestamp, lastActivity: event.timestamp)
        entries[key, default: Entry(session: session, arrival: arrivalCount)].apply(event, arrival: arrivalCount)
        return key
    }

    public func session(_ key: Session.Key) -> Session? {
        entries[key]?.session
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
        entries.values
            .filter { $0.session.key.udid == origin.udid && $0.session.key.pid == origin.pid }
            .max { ($0.session.lastActivity, $0.arrival) < ($1.session.lastActivity, $1.arrival) }?
            .session.key
    }
}

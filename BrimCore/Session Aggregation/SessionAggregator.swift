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

        if entries[key] == nil {
            endSessionsReplaced(by: event)
        }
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
            return Session.Key(process: event.origin.processID, session: sessionID)
        }
        guard case .contextExceeded = event.payload else { return nil }

        let process = event.origin.processID
        return mostRecentlyActiveSession(of: process) ?? Session.Key(process: process, session: .implicit(of: process))
    }

    /// A simulator runs one instance of an app, so a new process of it means the old one was relaunched or killed.
    /// Not applied on the Mac, where helpers, test hosts and second instances can share an app's bundle id while it runs.
    private mutating func endSessionsReplaced(by event: Event) {
        guard event.origin.udid != nil, let bundleID = event.origin.bundleID else { return }
        let process = event.origin.processID
        for (key, entry) in entries
        where key.process.udid == process.udid && key.process.pid != process.pid && entry.session.bundleID == bundleID
            && !entry.session.hasEnded && entry.session.lastActivity <= event.timestamp {
            entries[key]?.session.endedAt = event.timestamp
        }
    }

    /// Of the process's sessions, the one with the latest activity; on a tie, the one whose latest activity arrived last.
    private func mostRecentlyActiveSession(of process: ProcessID) -> Session.Key? {
        entries.values
            .filter { $0.session.key.process == process }
            .max { ($0.session.lastActivity, $0.arrival) < ($1.session.lastActivity, $1.arrival) }?
            .session.key
    }
}

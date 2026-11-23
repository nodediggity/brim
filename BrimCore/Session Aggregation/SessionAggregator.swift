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

        /// Folds in another session; its arrival counts when its latest activity is the later one, or arrived later.
        mutating func absorb(_ merged: Entry) {
            if (merged.session.lastActivity, merged.arrival) > (session.lastActivity, arrival) {
                arrival = merged.arrival
            }
            session.absorb(merged.session)
        }
    }

    private var entries: [Session.Key: Entry] = [:]
    /// The key of a session folded into another, to the key of the session it was folded into.
    private var links: [Session.Key: Session.Key] = [:]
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

        switch event.payload {
        case let .requestStarted(payload):
            return reconcile(key, request: payload.request)
        case let .requestCompleted(payload):
            return reconcile(key, request: payload.request)
        default:
            return key
        }
    }

    /// The session under `key`, or under the key of the session it was folded into.
    public func session(_ key: Session.Key) -> Session? {
        entries[canonicalKey(key)]?.session
    }

    /// The keys of the sessions folded into the session under `key`, or under the key of the session it was folded into,
    /// sorted by their text.
    public func mergedKeys(into key: Session.Key) -> [Session.Key] {
        let key = canonicalKey(key)
        return links.filter { $0.value == key }.keys.sorted { $0.description < $1.description }
    }

    private func canonicalKey(_ key: Session.Key) -> Session.Key {
        links[key] ?? key
    }

    /// The event's session. An overflow that names no session goes to the most recently active session of its process,
    /// or to that process's implicit session when it has none.
    private func targetKey(for event: Event) -> Session.Key? {
        if let sessionID = event.sessionID {
            return canonicalKey(Session.Key(processID: event.origin.processID, session: sessionID))
        }
        guard case .contextExceeded = event.payload else { return nil }

        let process = event.origin.processID
        return mostRecentlyActiveSession(of: process) ?? Session.Key(processID: process, session: .implicit(of: process))
    }

    /// A simulator runs one instance of an app, so a new process of it means the old one was relaunched or killed.
    /// Not applied on the Mac, where helpers, test hosts and second instances can share an app's bundle id while it runs.
    private mutating func endSessionsReplaced(by event: Event) {
        guard event.origin.udid != nil, let bundleID = event.origin.bundleID else { return }
        let process = event.origin.processID
        let replaced = entries.filter { key, entry in
            key.processID.udid == process.udid && key.processID.pid != process.pid && entry.session.bundleID == bundleID
        }
        for key in replaced.keys {
            entries[key]?.session.endReplaced(at: event.timestamp)
        }
    }

    /// Two sources report one real session under different ids. When the request just reported matches exactly one
    /// request of exactly one other session of the process, one that no source of this session reported, the two are folded.
    /// Returns the key of the session that holds the request afterwards.
    private mutating func reconcile(_ key: Session.Key, request id: RequestID) -> Session.Key {
        guard let session = entries[key]?.session, let request = session.request(id) else { return key }

        let candidates = entries.values.map(\.session).filter { other in
            other.key != key
                && other.key.processID == key.processID
                && other.sources.isDisjoint(with: session.sources)
                && other.requests.count { $0.isSameRequest(as: request) } == 1
        }
        guard candidates.count == 1, let other = candidates.first else { return key }

        let (kept, merged) = other.isKept(over: session) ? (other.key, session.key) : (session.key, other.key)
        if let mergedEntry = entries.removeValue(forKey: merged) {
            entries[kept]?.absorb(mergedEntry)
        }
        for (from, to) in links where to == merged {
            links[from] = kept
        }
        links[merged] = kept
        return kept
    }

    /// Of the process's sessions, the one with the latest activity; on a tie, the one whose latest activity arrived last.
    private func mostRecentlyActiveSession(of process: ProcessID) -> Session.Key? {
        entries.values
            .filter { $0.session.key.processID == process }
            .max { ($0.session.lastActivity, $0.arrival) < ($1.session.lastActivity, $1.arrival) }?
            .session.key
    }
}

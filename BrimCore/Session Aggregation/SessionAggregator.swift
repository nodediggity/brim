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
            if merged.recency > recency {
                arrival = merged.arrival
            }
            session.absorb(merged.session)
        }

        /// The latest activity, then when it arrived: the larger, the more recently active.
        var recency: (Double, Int) { (session.lastActivity, arrival) }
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

        guard let requestID = event.payload.requestID else { return key }
        return reconcile(key, request: requestID)
    }

    /// The session under `key`, or under the key of the session it was folded into.
    public func session(_ key: Session.Key) -> Session? {
        entries[canonicalKey(key)]?.session
    }

    /// The keys of the sessions folded into the session under `key`, or under the key of the session it was folded into,
    /// sorted by their text.
    public func mergedKeys(into key: Session.Key) -> [Session.Key] {
        let key = canonicalKey(key)
        return links.filter { $0.value == key }.keys.sorted()
    }

    /// The latest activity first; on a tie, the session whose latest activity arrived last.
    public var sessionsByRecentActivity: [Session] {
        entries.values.sorted { $0.recency > $1.recency }.map(\.session)
    }

    public var mostRecentlyActive: Session? {
        mostRecentEntry()?.session
    }

    /// How long a session that has not ended stays active without an event: ten minutes.
    public static let idleTimeoutMs: Double = 600_000

    /// The sessions that have not ended and had an event within `idleTimeout` of `now`, in recent-activity order.
    public func activeSessions(now: Double, idleTimeout: Double = idleTimeoutMs) -> [Session] {
        sessionsByRecentActivity.filter { Self.isActive($0, now: now, idleTimeout: idleTimeout) }
    }

    /// How long the most recently active session stays shown after it ends, when no session is active: eight seconds.
    public static let endedLingerMs: Double = 8_000

    /// The active sessions, else the most recently active session for under `linger` after it ended,
    /// so a run of sessions carries on from one to the next instead of flashing idle between them.
    public func shownSessions(now: Double, idleTimeout: Double = idleTimeoutMs, linger: Double = endedLingerMs) -> [Session] {
        Self.shown(sessionsByRecentActivity, now: now, idleTimeout: idleTimeout, linger: linger)
    }

    /// `shownSessions` from sessions already sorted by recent activity.
    static func shown(_ sessions: [Session], now: Double, idleTimeout: Double = idleTimeoutMs, linger: Double = endedLingerMs) -> [Session] {
        let active = sessions.filter { isActive($0, now: now, idleTimeout: idleTimeout) }
        guard active.isEmpty, let recent = sessions.first, let endedAt = recent.endedAt, now - endedAt < linger else {
            return active
        }
        return [recent]
    }

    /// The sessions grouped by simulator, then by app process, every level newest first by when it first appeared (a
    /// group by its earliest session's start), ties by identifier, so later activity never moves a session or a group.
    public var groupedBySimulator: [SimulatorGroup] {
        entries.values.map(\.session)
            .newestFirst(appearedAt: \.startedAt, id: \.key)
            .grouped(by: \.key.processID)
            .map { AppGroup(processID: $0.key, sessions: $0.elements) }
            .newestFirst(appearedAt: \.firstStart, id: \.id)
            .grouped(by: \.processID.udid)
            .map { SimulatorGroup(udid: $0.key, apps: $0.elements) }
            .newestFirst(appearedAt: \.firstStart, id: \.id)
    }

    /// Deletes the matching sessions and forgets the keys folded into them.
    public mutating func removeSessions(where shouldRemove: (Session) -> Bool) {
        entries = entries.filter { !shouldRemove($0.value.session) }
        links = links.filter { entries[$0.value] != nil }
    }

    /// Clears every request's captured text and changes nothing else.
    public mutating func removeCapturedText() {
        for index in entries.values.indices {
            entries.values[index].session.removeCapturedText()
        }
    }

    /// Each process's sessions numbered from 1 by when they started, then by key text.
    public var sessionNumbers: [Session.Key: Int] {
        let byStart = entries.values.map(\.session).sorted { ($0.startedAt, $0.key) < ($1.startedAt, $1.key) }
        var numbers: [Session.Key: Int] = [:]
        for process in byStart.grouped(by: \.key.processID) {
            for (index, session) in process.elements.enumerated() {
                numbers[session.key] = index + 1
            }
        }
        return numbers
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

        let candidate = entries.values.single { entry in
            entry.session.key != key
                && entry.session.key.processID == key.processID
                && entry.session.sources.isDisjoint(with: session.sources)
                && entry.session.requests.single { $0.isSameRequest(as: request) } != nil
        }
        guard let other = candidate?.session else { return key }

        let (kept, merged) = Self.isKept(other, over: session) ? (other.key, session.key) : (session.key, other.key)
        if let mergedEntry = entries.removeValue(forKey: merged) {
            entries[kept]?.absorb(mergedEntry)
        }
        for (from, to) in links where to == merged {
            links[from] = kept
        }
        links[merged] = kept
        return kept
    }

    /// Whether `session`, rather than `other`, is kept when the two are folded into one: the one the probe reported,
    /// else the one a `session.started` announced, else the one that started first, else the one whose key sorts first.
    private static func isKept(_ session: Session, over other: Session) -> Bool {
        let probe = session.sources.contains(.probe), otherProbe = other.sources.contains(.probe)
        if probe != otherProbe { return probe }
        if session.isImplicit != other.isImplicit { return !session.isImplicit }
        if session.startedAt != other.startedAt { return session.startedAt < other.startedAt }
        return session.key < other.key
    }

    private func mostRecentlyActiveSession(of process: ProcessID) -> Session.Key? {
        mostRecentEntry { $0.session.key.processID == process }?.session.key
    }

    /// Of the entries that satisfy `predicate`, the one with the latest activity; on a tie, the one whose latest activity arrived last.
    private func mostRecentEntry(where predicate: (Entry) -> Bool = { _ in true }) -> Entry? {
        entries.values.filter(predicate).max { $0.recency < $1.recency }
    }

    static func isActive(_ session: Session, now: Double, idleTimeout: Double = idleTimeoutMs) -> Bool {
        !session.hasEnded && now - session.lastActivity <= idleTimeout
    }

    /// Activity within the idle timeout, exclusive, so a request that never completed stops showing as in flight once its
    /// session is that old. At exactly the timeout, a session is still active but no longer live.
    static func isLive(_ session: Session, now: Double, idleTimeout: Double = idleTimeoutMs) -> Bool {
        now - session.lastActivity < idleTimeout
    }
}

extension Session {
    /// A request is waiting for its response and the session is still live, so the wait isn't a request that never completed.
    public func isResponding(now: Double) -> Bool {
        isResponding && SessionAggregator.isLive(self, now: now)
    }
}

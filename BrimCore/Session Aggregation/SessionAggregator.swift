/// Folds events, in arrival order, into sessions; the caller runs the storage policy first.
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
        mutating func foldIn(_ copy: Entry) {
            if copy.recency > recency {
                arrival = copy.arrival
            }
            session.foldIn(copy.session)
        }

        /// The latest activity, then when it arrived: the larger, the more recently active.
        var recency: (Double, Int) { (session.lastActivity, arrival) }
    }

    private var entries: [Session.Key: Entry] = [:]
    private var folds: [Session.Key: Session.Key] = [:]
    private var arrivalCount = 0

    public init() {}

    /// The key of the session the event changed, or `nil`.
    public mutating func apply(_ event: Event) -> Session.Key? {
        guard let key = targetKey(for: event) else { return nil }

        if entries[key] == nil {
            endSessionsReplaced(by: event)
        }
        arrivalCount += 1
        let session = Session(key: key, isImplicit: true, startedAt: event.timestamp, lastActivity: event.timestamp)
        entries[key, default: Entry(session: session, arrival: arrivalCount)].apply(event, arrival: arrivalCount)

        guard let requestID = event.payload.requestID else { return key }
        return foldCopy(of: key, request: requestID)
    }

    /// Also finds a session by the key of a copy folded into it.
    public func session(_ key: Session.Key) -> Session? {
        entries[canonicalKey(key)]?.session
    }

    /// Sorted by their text.
    public func foldedKeys(into key: Session.Key) -> [Session.Key] {
        let key = canonicalKey(key)
        return folds.filter { $0.value == key }.keys.sorted()
    }

    /// The latest activity first; on a tie, the session whose latest activity arrived last.
    public var sessionsByRecentActivity: [Session] {
        entries.values.sorted { $0.recency > $1.recency }.map(\.session)
    }

    public func shownSessions(now: Double, idleTimeout: Double = Session.idleTimeoutMs, linger: Double = Session.endedLingerMs) -> [Session] {
        sessionsByRecentActivity.shown(now: now, idleTimeout: idleTimeout, linger: linger)
    }

    /// Every level newest first by when it first appeared, ties by identifier, so later activity never moves anything.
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

    public mutating func removeSessions(where shouldRemove: (Session) -> Bool) {
        entries = entries.filter { !shouldRemove($0.value.session) }
        folds = folds.filter { entries[$0.value] != nil }
    }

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
        folds[key] ?? key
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

    /// Returns the key of the session that holds the request afterwards.
    private mutating func foldCopy(of key: Session.Key, request id: RequestID) -> Session.Key {
        guard let session = entries[key]?.session, let request = session.request(id) else { return key }

        let candidate = entries.values.single { entry in
            entry.session.key != key
                && entry.session.key.processID == key.processID
                && entry.session.sources.isDisjoint(with: session.sources)
                && entry.session.requests.single { $0.isSameRequest(as: request) } != nil
        }
        guard let other = candidate?.session else { return key }

        let (kept, copy) = Self.isKept(other, over: session) ? (other.key, session.key) : (session.key, other.key)
        if let copyEntry = entries.removeValue(forKey: copy) {
            entries[kept]?.foldIn(copyEntry)
        }
        for (from, to) in folds where to == copy {
            folds[from] = kept
        }
        folds[copy] = kept
        return kept
    }

    /// Whether `session`, rather than `other`, is kept when the two are folded into one: the one the probe reported,
    /// else the one a `session.started` announced, else the one that started first, else the one whose key sorts first.
    private static func isKept(_ session: Session, over other: Session) -> Bool {
        let probe = session.sources.contains(.probe)
        let otherProbe = other.sources.contains(.probe)
        if probe != otherProbe { return probe }
        if session.isImplicit != other.isImplicit { return !session.isImplicit }
        if session.startedAt != other.startedAt { return session.startedAt < other.startedAt }
        return session.key < other.key
    }

    private func mostRecentlyActiveSession(of process: ProcessID) -> Session.Key? {
        mostRecentEntry { $0.session.key.processID == process }?.session.key
    }

    /// On a tie, the one whose latest activity arrived last.
    private func mostRecentEntry(where predicate: (Entry) -> Bool = { _ in true }) -> Entry? {
        entries.values.filter(predicate).max { $0.recency < $1.recency }
    }

}

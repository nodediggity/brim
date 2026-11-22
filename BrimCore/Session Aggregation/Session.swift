/// One language model session of one app process, as the aggregator has folded it from events.
public struct Session: Sendable, Hashable {
    /// Identifies a session: session ids are unique only within the process that created them.
    public struct Key: Sendable, Hashable {
        /// The simulator's UDID; absent for a process on the Mac itself.
        public var udid: String?
        public var pid: Int
        public var session: SessionID

        public init(udid: String? = nil, pid: Int, session: SessionID) {
            self.udid = udid
            self.pid = pid
            self.session = session
        }
    }

    public var key: Key
    public var bundleID: String?
    /// The executable's name.
    public var process: String?
    /// Every kind of source that reported an event for the session.
    public var sources: Set<Event.SourceKind>
    public var model: String?
    /// The context window size in tokens.
    public var contextSize: Int?
    public var toolCount: Int?
    public var instructionsTokens: Int?
    /// Created by an event other than `session.started`, and no `session.started` has arrived since.
    public var isImplicit: Bool
    /// In milliseconds since the Unix epoch, like every time here.
    public var startedAt: Double
    /// The latest event time applied to the session. Never moves back.
    public var lastActivity: Double
    public var endedAt: Double?

    public init(
        key: Key,
        bundleID: String? = nil,
        process: String? = nil,
        sources: Set<Event.SourceKind> = [],
        model: String? = nil,
        contextSize: Int? = nil,
        toolCount: Int? = nil,
        instructionsTokens: Int? = nil,
        isImplicit: Bool,
        startedAt: Double,
        lastActivity: Double,
        endedAt: Double? = nil
    ) {
        self.key = key
        self.bundleID = bundleID
        self.process = process
        self.sources = sources
        self.model = model
        self.contextSize = contextSize
        self.toolCount = toolCount
        self.instructionsTokens = instructionsTokens
        self.isImplicit = isImplicit
        self.startedAt = startedAt
        self.lastActivity = lastActivity
        self.endedAt = endedAt
    }

    public var hasEnded: Bool { endedAt != nil }
}

extension Session.Key: CustomStringConvertible {
    /// `<udid or "host">/<pid>/<session>`: the tie-break when sorting, and the key for user-given names.
    public var description: String {
        "\(udid ?? "host")/\(pid)/\(session.rawValue)"
    }
}

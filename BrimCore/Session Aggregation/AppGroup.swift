/// The sessions of one app process.
public struct AppGroup: Sendable, Hashable, Identifiable {
    public var processID: ProcessID
    /// Most recently active first.
    public var sessions: [Session]

    public init(processID: ProcessID, sessions: [Session]) {
        self.processID = processID
        self.sessions = sessions
    }

    /// `<udid or "host">/<pid>`.
    public var id: String { processID.description }

    /// The first non-empty bundle id among the sessions, most recently active first.
    public var bundleID: String? {
        sessions.lazy.compactMap(\.bundleID).first { !$0.isEmpty }
    }

    /// The most recently active session's.
    public var appName: String { sessions.first?.appName ?? "" }

    public var lastActivity: Double { sessions.map(\.lastActivity).max() ?? 0 }
}

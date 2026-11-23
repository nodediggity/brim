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

    /// The first non-empty process name among the sessions, most recently active first,
    /// else the last part of the bundle id, else `pid <pid>`.
    public var appName: String {
        let process = sessions.lazy.compactMap(\.process).first { !$0.isEmpty }
        return Session.appName(process: process, bundleID: bundleID, pid: processID.pid)
    }

    public var appInitials: String {
        Session.appInitials(of: appName)
    }

    /// The most recently active session's.
    public var lastActivity: Double { sessions.first?.lastActivity ?? 0 }
}

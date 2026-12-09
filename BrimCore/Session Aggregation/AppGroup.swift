/// The sessions of one app process.
public struct AppGroup: Sendable, Hashable, Identifiable {
    public var processID: ProcessID
    /// Newest first.
    public var sessions: [Session]

    public init(processID: ProcessID, sessions: [Session]) {
        self.processID = processID
        self.sessions = sessions
    }

    public var id: String { processID.description }

    public var bundleID: String? {
        sessions.lazy.compactMap(\.bundleID).first { !$0.isEmpty }
    }

    public var appName: String? {
        let process = sessions.lazy.compactMap(\.process).first { !$0.isEmpty }
        return Session.appName(process: process, bundleID: bundleID)
    }

    public var firstStart: Double { sessions.map(\.startedAt).min() ?? 0 }
}

/// The app groups of one simulator, or of the Mac when `udid` is `nil`.
public struct SimulatorGroup: Sendable, Hashable, Identifiable {
    public var udid: String?
    /// Newest first.
    public var apps: [AppGroup]

    public init(udid: String?, apps: [AppGroup]) {
        self.udid = udid
        self.apps = apps
    }

    /// The udid, or `host` for the Mac.
    public var id: String { udid ?? ProcessID.hostLabel }

    public var lastActivity: Double { apps.map(\.lastActivity).max() ?? 0 }

    /// When the earliest session of any app started.
    public var firstStart: Double { apps.map(\.firstStart).min() ?? 0 }
}

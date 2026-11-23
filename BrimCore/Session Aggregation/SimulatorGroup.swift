/// The app groups of one simulator, or of the Mac when `udid` is `nil`.
public struct SimulatorGroup: Sendable, Hashable, Identifiable {
    public var udid: String?
    /// Most recently active first.
    public var apps: [AppGroup]

    public init(udid: String?, apps: [AppGroup]) {
        self.udid = udid
        self.apps = apps
    }

    /// The udid, or `host` for the Mac.
    public var id: String { udid ?? ProcessID.hostLabel }

    public var lastActivity: Double { apps.first?.lastActivity ?? 0 }
}

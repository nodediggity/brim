/// A simulator as listed by CoreSimulator.
public struct SimulatorDevice: Sendable, Hashable {
    public let udid: String
    public let name: String
    /// `Booted`, `Shutdown` and so on, as listed.
    public let state: String
    public let isAvailable: Bool
    public let deviceTypeIdentifier: String?
    public let runtime: SimulatorRuntime

    public init(udid: String, name: String, state: String, isAvailable: Bool, deviceTypeIdentifier: String?, runtime: SimulatorRuntime) {
        self.udid = udid
        self.name = name
        self.state = state
        self.isAvailable = isAvailable
        self.deviceTypeIdentifier = deviceTypeIdentifier
        self.runtime = runtime
    }

    public var isBooted: Bool { state == "Booted" }
}

extension [SimulatorDevice] {
    /// By runtime identifier, then name, then UDID.
    func sortedForListing() -> [SimulatorDevice] {
        sorted { ($0.runtime.identifier, $0.name, $0.udid) < ($1.runtime.identifier, $1.name, $1.udid) }
    }
}

extension [SimulatorDevice] {
    /// The listed simulator with `udid`; none for the Mac.
    func device(udid: String?) -> SimulatorDevice? {
        udid.flatMap { udid in first { $0.udid == udid } }
    }
}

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

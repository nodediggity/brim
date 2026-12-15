/// What Brim knows of relaunching apps with the probe, as a value the popover is worded from.
public struct AppRelaunches {
    public var probeServerIsOn: Bool
    public var probeIsBundled: Bool
    /// Only apps whose relaunch is running or failed.
    public var states: [ProcessID: ProbeRelaunches.State]

    public init(probeServerIsOn: Bool = false, probeIsBundled: Bool = false, states: [ProcessID: ProbeRelaunches.State] = [:]) {
        self.probeServerIsOn = probeServerIsOn
        self.probeIsBundled = probeIsBundled
        self.states = states
    }

    public func unavailability(of process: ProcessID, bundleID: String?, simulators: [SimulatorDevice]) -> RelaunchUnavailable? {
        RelaunchUnavailable.reason(
            udid: process.udid, bundleID: bundleID, simulators: simulators, probeServerIsOn: probeServerIsOn,
            probeIsBundled: probeIsBundled)
    }
}

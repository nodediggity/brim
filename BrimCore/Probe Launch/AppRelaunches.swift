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

    /// The first reason that applies, in the order of the cases, or `nil` when the app can be relaunched.
    public func unavailability(of process: ProcessID, bundleID: String?, simulators: [SimulatorDevice]) -> RelaunchUnavailable? {
        guard let udid = process.udid else { return .notOnASimulator }
        guard let bundleID, !bundleID.isEmpty else { return .bundleIDUnknown }
        guard simulators.device(udid: udid)?.isBooted == true else { return .simulatorNotRunning }
        guard probeServerIsOn else { return .probeServerOff }
        guard probeIsBundled else { return .probeNotBundled }
        return nil
    }
}

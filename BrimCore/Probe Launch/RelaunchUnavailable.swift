/// Why an app can't be relaunched with the probe.
public enum RelaunchUnavailable: Sendable, Hashable {
    case notOnASimulator
    case bundleIDUnknown
    case simulatorNotRunning
    case probeServerOff
    case probeNotBundled

    /// The first reason that applies, in the order of the cases, or `nil` when the app can be relaunched.
    public static func reason(
        udid: String?, bundleID: String?, simulators: [SimulatorDevice], probeServerIsOn: Bool, probeIsBundled: Bool
    ) -> RelaunchUnavailable? {
        guard let udid else { return .notOnASimulator }
        guard let bundleID, !bundleID.isEmpty else { return .bundleIDUnknown }
        guard simulators.device(udid: udid)?.isBooted == true else { return .simulatorNotRunning }
        guard probeServerIsOn else { return .probeServerOff }
        guard probeIsBundled else { return .probeNotBundled }
        return nil
    }
}

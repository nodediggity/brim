/// Why an app can't be relaunched with the probe.
public enum RelaunchUnavailable: Sendable, Hashable {
    case notOnASimulator
    case bundleIDUnknown
    case simulatorNotRunning
    case probeServerOff
    case probeNotBundled
}

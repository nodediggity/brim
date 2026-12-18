/// How Brim relaunches apps with the probe, as the app composes it.
public struct ProbeRelaunchConfiguration {
    public var probeServerIsOn: Bool
    public var probeIsBundled: Bool
    public var launch: ProbeRelaunches.Launch

    public init(probeServerIsOn: Bool, probeIsBundled: Bool, launch: @escaping ProbeRelaunches.Launch) {
        self.probeServerIsOn = probeServerIsOn
        self.probeIsBundled = probeIsBundled
        self.launch = launch
    }

    /// Without the probe server or the probe, so no app can be relaunched.
    public static var unavailable: ProbeRelaunchConfiguration {
        ProbeRelaunchConfiguration(
            probeServerIsOn: false, probeIsBundled: false, launch: { _, _, _ in throw CancellationError() })
    }
}

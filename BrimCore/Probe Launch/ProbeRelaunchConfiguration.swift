/// How Brim relaunches apps with the probe, as the app composes it.
public struct ProbeRelaunchConfiguration {
    public var probeServerIsOn: Bool
    public var probeIsBundled: Bool
    public var launch: ProbeRelaunches.Launch
    /// Told of each app relaunched, with its bundle id and new pid.
    public var relaunched: @MainActor (_ bundleID: String, _ pid: Int32) -> Void

    public init(
        probeServerIsOn: Bool, probeIsBundled: Bool, launch: @escaping ProbeRelaunches.Launch,
        relaunched: @escaping @MainActor (_ bundleID: String, _ pid: Int32) -> Void
    ) {
        self.probeServerIsOn = probeServerIsOn
        self.probeIsBundled = probeIsBundled
        self.launch = launch
        self.relaunched = relaunched
    }

    /// Without the probe server or the probe, so no app can be relaunched.
    public static var unavailable: ProbeRelaunchConfiguration {
        ProbeRelaunchConfiguration(
            probeServerIsOn: false, probeIsBundled: false, launch: { _, _, _ in throw CancellationError() }, relaunched: { _, _ in })
    }
}

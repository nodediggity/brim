/// Whether the probe may hook this process, decided before anything is patched.
public enum ProbeGuard {
    /// Hook the process, or leave it untouched and say why.
    public enum Decision: Hashable, Sendable {
        case proceed
        case disable(reason: String)
    }

    public static let disabledKey = "BRIM_PROBE_DISABLED"
    /// Hooks a runtime whose major is newer than every entry in the symbol table.
    public static let allowUntestedKey = "BRIM_PROBE_ALLOW_UNTESTED"
    /// The first major with Foundation Models.
    public static let minimumMajor = 26

    /// `runtime` is the system's version, such as `27.1`, and `tableRuntimes` the versions the symbol table has entries for.
    public static func decide(environment: [String: String], platform: ProbePlatform, runtime: String, tableRuntimes: [String]) -> Decision {
        if environment[disabledKey] == "1" {
            return .disable(reason: "\(disabledKey)=1")
        }
        guard let major = RuntimeVersion.components(runtime).first else {
            return .disable(reason: "unknown runtime version \"\(runtime)\"")
        }
        if major < minimumMajor {
            return .disable(reason: "\(platform.rawValue) \(runtime) has no Foundation Models (needs \(platform.rawValue) \(minimumMajor) or later)")
        }
        if let newest = tableRuntimes.max(by: RuntimeVersion.precedes), let newestMajor = RuntimeVersion.components(newest).first,
            major > newestMajor, environment[allowUntestedKey] != "1"
        {
            return .disable(
                reason:
                    "\(platform.rawValue) \(runtime) is newer than the probe's symbol table (newest: \(newest)); set \(allowUntestedKey)=1 to try it")
        }
        return .proceed
    }
}

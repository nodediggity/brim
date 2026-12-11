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

    /// `runtime` is the simulator's version, such as `27.1`, and `tableRuntimes` the versions the symbol table has entries for.
    public static func decide(environment: [String: String], runtime: String, tableRuntimes: [String]) -> Decision {
        if environment[disabledKey] == "1" {
            return .disable(reason: "\(disabledKey)=1")
        }
        guard let major = RuntimeVersion.components(runtime).first else {
            return .disable(reason: "unknown runtime version \"\(runtime)\"")
        }
        if major < minimumMajor {
            return .disable(reason: "iOS \(runtime) has no Foundation Models (needs iOS \(minimumMajor) or later)")
        }
        // A new major can change what the trampolines and the error hook rely on, so it waits for its own symbols.
        if let newest = tableRuntimes.max(by: RuntimeVersion.precedes), let newestMajor = RuntimeVersion.components(newest).first,
           major > newestMajor, environment[allowUntestedKey] != "1" {
            return .disable(reason: "iOS \(runtime) is newer than the probe's symbol table (newest: \(newest)); set \(allowUntestedKey)=1 to try it")
        }
        return .proceed
    }
}

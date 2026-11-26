/// Something worth telling the developer about a simulator's runtime.
public enum RuntimeNote: Sendable, Hashable {
    /// The simulator runs model requests on the Mac's model, and some features, such as tool calling,
    /// fail when the two major versions differ.
    case hostMismatch(hostMajor: Int, runtimeMajor: Int)
    /// iOS 26 logs request timing but no token counts.
    case noTokenCountsInLog

    public static func notes(for runtime: SimulatorRuntime, hostMajor: Int) -> [RuntimeNote] {
        guard runtime.platform == "iOS", let major = runtime.majorVersion else { return [] }
        var notes: [RuntimeNote] = []
        if major != hostMajor {
            notes.append(.hostMismatch(hostMajor: hostMajor, runtimeMajor: major))
        }
        if major < 27 {
            notes.append(.noTokenCountsInLog)
        }
        return notes
    }
}

/// Which shown sessions the overview lists, as a summary tile chooses them.
public enum SessionFilter: Equatable, Sendable {
    case critical
    case ranOutOfContext

    /// Whether a session at `level` is listed.
    public func keeps(_ level: ContextBudget.Level) -> Bool {
        switch self {
        case .critical: level == .critical
        case .ranOutOfContext: level == .exceeded
        }
    }
}

/// How full a session's context is, and the level that fill reaches under two thresholds.
public struct ContextBudget: Sendable, Hashable {
    /// `tokens / contextSize`, which goes past 1 when the context overflows.
    /// Unknown when either is unknown or the size is not positive.
    public static func fill(tokens: Int?, contextSize: Int?) -> Double? {
        guard let tokens, let contextSize, contextSize > 0 else { return nil }
        return Double(tokens) / Double(contextSize)
    }
}

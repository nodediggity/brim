/// How full a session's context is, and the level that fill reaches under two thresholds.
public struct ContextBudget: Sendable, Hashable {
    /// The fill from which the level is `warning`.
    public let warningThreshold: Double
    /// The fill from which the level is `critical`.
    public let criticalThreshold: Double

    public static let `default` = ContextBudget(uncheckedWarning: 0.60, critical: 0.85)

    /// `nil` unless `0 < warning < critical ≤ 1`.
    public init?(warning: Double, critical: Double) {
        guard warning > 0, warning < critical, critical <= 1 else { return nil }
        self.init(uncheckedWarning: warning, critical: critical)
    }

    private init(uncheckedWarning warning: Double, critical: Double) {
        warningThreshold = warning
        criticalThreshold = critical
    }

    /// `tokens / contextSize`, which goes past 1 when the context overflows.
    /// Unknown when either is unknown or the size is not positive.
    public static func fill(tokens: Int?, contextSize: Int?) -> Double? {
        guard let tokens, let contextSize, contextSize > 0 else { return nil }
        return Double(tokens) / Double(contextSize)
    }
}

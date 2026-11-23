/// How full a session's context is, and the level that fill reaches under two thresholds.
public struct ContextBudget: Sendable, Hashable {
    /// Ordered from the least to the most severe.
    public enum Level: Sendable, Hashable, Comparable {
        case unknown, ok, warning, critical, exceeded
    }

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

    /// Once the context has overflowed, `exceeded` whatever the numbers.
    public func level(tokens: Int?, contextSize: Int?, overflowed: Bool = false) -> Level {
        if overflowed { return .exceeded }
        guard let fill = Self.fill(tokens: tokens, contextSize: contextSize) else { return .unknown }
        if fill > 1 { return .exceeded }
        if fill >= criticalThreshold { return .critical }
        if fill >= warningThreshold { return .warning }
        return .ok
    }

    public static func fill(for session: Session) -> Double? {
        fill(tokens: session.contextTokens, contextSize: session.contextSize)
    }

    public func level(for session: Session) -> Level {
        level(tokens: session.contextTokens, contextSize: session.contextSize, overflowed: session.hasOverflowed)
    }
}

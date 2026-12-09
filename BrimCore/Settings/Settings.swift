/// What the user chose in Settings, always valid.
public struct Settings: Sendable, Equatable {
    /// Whole percentages, so thresholds a step apart never compare equal by rounding.
    public let warningPercent: Int
    public let criticalPercent: Int
    public let logSourceEnabled: Bool
    public let predicateOverride: String?
    public let retentionDays: Int

    public static let retentionRange = 1...90

    /// Thresholds that don't make a budget both go back to the defaults.
    public init(
        warningPercent: Int = 60, criticalPercent: Int = 85, logSourceEnabled: Bool = true,
        predicateOverride: String? = nil, retentionDays: Int = 7
    ) {
        let valid = ContextBudget(warning: Double(warningPercent) / 100, critical: Double(criticalPercent) / 100) != nil
        self.warningPercent = valid ? warningPercent : 60
        self.criticalPercent = valid ? criticalPercent : 85
        self.logSourceEnabled = logSourceEnabled
        self.predicateOverride = predicateOverride.flatMap(LogStreamCommand.override(for:))
        self.retentionDays = min(max(retentionDays, Self.retentionRange.lowerBound), Self.retentionRange.upperBound)
    }

    public var budget: ContextBudget {
        ContextBudget(warning: Double(warningPercent) / 100, critical: Double(criticalPercent) / 100) ?? .default
    }

    public var retention: Retention {
        Retention(days: retentionDays)
    }
}

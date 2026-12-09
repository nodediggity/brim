/// What the user chose in Settings, always valid.
public struct Settings: Sendable, Equatable {
    /// Whole percentages, so thresholds a step apart never compare equal by rounding.
    public private(set) var warningPercent: Int
    public private(set) var criticalPercent: Int
    public private(set) var logSourceEnabled: Bool
    public private(set) var predicateOverride: String?
    public private(set) var retentionDays: Int

    public static let warningRange = 30...95
    public static let criticalRange = 35...100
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
        self.retentionDays = retentionDays.clamped(to: Self.retentionRange)
    }

    /// Pushes critical 5 above a warning that reaches it, so the two never cross.
    public mutating func setWarning(_ percent: Int) {
        warningPercent = percent.clamped(to: Self.warningRange)
        if warningPercent >= criticalPercent { criticalPercent = min(warningPercent + 5, Self.criticalRange.upperBound) }
    }

    /// Pushes warning 5 below a critical that reaches it, so the two never cross.
    public mutating func setCritical(_ percent: Int) {
        criticalPercent = percent.clamped(to: Self.criticalRange)
        if criticalPercent <= warningPercent { warningPercent = criticalPercent - 5 }
    }

    public mutating func restoreDefaultThresholds() {
        warningPercent = 60
        criticalPercent = 85
    }

    public mutating func setLogSourceEnabled(_ enabled: Bool) {
        logSourceEnabled = enabled
    }

    /// Kept trimmed, and as none when blank or the built-in one.
    public mutating func setPredicateOverride(_ text: String?) {
        predicateOverride = text.flatMap(LogStreamCommand.override(for:))
    }

    public mutating func setRetentionDays(_ days: Int) {
        retentionDays = days.clamped(to: Self.retentionRange)
    }

    public var budget: ContextBudget {
        ContextBudget(warning: Double(warningPercent) / 100, critical: Double(criticalPercent) / 100) ?? .default
    }

    public var retention: Retention {
        Retention(days: retentionDays)
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

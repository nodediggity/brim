/// What the user chose in Settings, always valid.
public struct Settings: Sendable, Equatable {
    /// Whole percentages, so thresholds a step apart never compare equal by rounding.
    public private(set) var warningPercent: Int
    public private(set) var criticalPercent: Int
    public private(set) var notificationsEnabled: Bool
    public private(set) var logSourceEnabled: Bool
    public private(set) var probeSourceEnabled: Bool
    public private(set) var predicateOverride: String?
    public private(set) var retentionDays: Int
    public private(set) var captureText: Bool

    public static let warningRange = 30...95
    public static let criticalRange = 35...100
    public static let retentionRange = 1...90
    public static let defaultWarningPercent = 60
    public static let defaultCriticalPercent = 85

    /// Thresholds out of their ranges, or that don't make a budget, both go back to the defaults.
    public init(
        warningPercent: Int = defaultWarningPercent, criticalPercent: Int = defaultCriticalPercent, notificationsEnabled: Bool = true,
        logSourceEnabled: Bool = true, probeSourceEnabled: Bool = true, predicateOverride: String? = nil, retentionDays: Int = 7,
        captureText: Bool = false
    ) {
        let valid =
            Self.warningRange.contains(warningPercent) && Self.criticalRange.contains(criticalPercent)
            && Self.budget(warningPercent, criticalPercent) != nil
        self.warningPercent = valid ? warningPercent : Self.defaultWarningPercent
        self.criticalPercent = valid ? criticalPercent : Self.defaultCriticalPercent
        self.notificationsEnabled = notificationsEnabled
        self.logSourceEnabled = logSourceEnabled
        self.probeSourceEnabled = probeSourceEnabled
        self.predicateOverride = predicateOverride.flatMap(LogStreamCommand.override(for:))
        self.retentionDays = retentionDays.clamped(to: Self.retentionRange)
        self.captureText = captureText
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
        warningPercent = Self.defaultWarningPercent
        criticalPercent = Self.defaultCriticalPercent
    }

    public mutating func setNotificationsEnabled(_ enabled: Bool) {
        notificationsEnabled = enabled
    }

    public mutating func setLogSourceEnabled(_ enabled: Bool) {
        logSourceEnabled = enabled
    }

    public mutating func setProbeSourceEnabled(_ enabled: Bool) {
        probeSourceEnabled = enabled
    }

    /// Kept trimmed, and as none when blank or the built-in one.
    public mutating func setPredicateOverride(_ text: String?) {
        predicateOverride = text.flatMap(LogStreamCommand.override(for:))
    }

    public mutating func setCaptureText(_ captureText: Bool) {
        self.captureText = captureText
    }

    public mutating func setRetentionDays(_ days: Int) {
        retentionDays = days.clamped(to: Self.retentionRange)
    }

    public var budget: ContextBudget {
        Self.budget(warningPercent, criticalPercent) ?? .default
    }

    private static func budget(_ warningPercent: Int, _ criticalPercent: Int) -> ContextBudget? {
        ContextBudget(warning: Double(warningPercent) / 100, critical: Double(criticalPercent) / 100)
    }

    public var retention: Retention {
        Retention(days: retentionDays)
    }
}

extension Int {
    fileprivate func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

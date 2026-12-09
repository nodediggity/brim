/// What is wrong with one attempt at a simulator's log stream, from its parser's diagnostics.
public struct LogStreamProblem: Sendable {
    /// Model lines read without any decoding before the log's format counts as not understood.
    public static let silentLossAfter = 20
    /// How often a growing count of unrecognised lines is reported.
    public static let countReportInterval: Duration = .seconds(1)

    public private(set) var current: SourceHealth.Problem?
    private var unrecognisedSeen = 0
    private var reportedAt: ContinuousClock.Instant?

    public init() {}

    /// Whether to report now: any change at once, except a growing unrecognised count, at most once per
    /// `countReportInterval`.
    public mutating func update(with diagnostics: FoundationModelsLogParser.Diagnostics, gaveEvents: Bool, at now: ContinuousClock.Instant) -> Bool {
        let found = problem(after: diagnostics, gaveEvents: gaveEvents)
        unrecognisedSeen = diagnostics.unrecognisedLines
        guard found != current else { return false }
        let isCountGrowing = Self.isUnrecognised(found) && Self.isUnrecognised(current)
        current = found
        if isCountGrowing, let reportedAt, now - reportedAt < Self.countReportInterval {
            return false
        }
        reportedAt = now
        return true
    }

    private func problem(after diagnostics: FoundationModelsLogParser.Diagnostics, gaveEvents: Bool) -> SourceHealth.Problem? {
        if gaveEvents {
            return nil
        }
        if diagnostics.unrecognisedLines > unrecognisedSeen {
            return .unrecognisedLogLines(count: diagnostics.unrecognisedLines, last: diagnostics.lastUnrecognised ?? "")
        }
        if current == nil, diagnostics.modelLinesDecoded == 0, diagnostics.modelLinesRead >= Self.silentLossAfter {
            return .logFormatNotUnderstood
        }
        return current
    }

    private static func isUnrecognised(_ problem: SourceHealth.Problem?) -> Bool {
        if case .unrecognisedLogLines = problem { true } else { false }
    }
}

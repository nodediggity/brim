/// What the inspector draws for a session: the context after each request, split into what fills it.
public struct SessionTimeline: Sendable, Hashable {
    /// The context after one completed, measured request, bottom to top.
    public struct Bar: Sendable, Hashable {
        /// The request's number, so numbers skip the requests without a bar.
        public let number: Int
        public let segments: [SessionInsights.Segment]

        public var total: Int { segments.reduce(0) { $0 + $1.tokens.count } }
    }

    /// One completed request in the conversation list. A failed one has no counts.
    public struct Turn: Sendable, Hashable {
        public let number: Int
        /// What the request added: the prompt and the framework's per-turn overhead. For the setup row, its input minus the setup.
        public let prompt: Int?
        public let response: Int?
        /// The setup row while the session's setup is unmeasured, so its prompt still holds the setup.
        public let includesSetup: Bool
        /// Noticeably longer than the session's other prompts.
        public fileprivate(set) var isLongPrompt = false
        public let exactness: Event.Exactness?
    }

    /// A request that hasn't happened, at the session's average growth.
    public struct Projection: Sendable, Hashable {
        public let number: Int
        /// At most the context size.
        public let total: Int
        /// Over the context size: this request would fail.
        public let overflows: Bool
    }

    public let bars: [Bar]
    /// An estimate: the next requests from the last bar until the context would overflow, at most `maxProjections`.
    public let projections: [Projection]
    /// The average turn growth, rounded, that the projection adds per request.
    public let projectionStep: Int?
    /// The first projected request at or past the warning or critical threshold, when the last bar is below it.
    public let crossesWarningAt: Int?
    public let crossesCriticalAt: Int?
    public let overflowsAt: Int?
    public let turns: [Turn]
    public let instructions: Int?
    public let toolDefinitions: Int?
    public let toolCount: Int?
    public let outputFormat: Int?
    public let contextSize: Int?

    public static let maxProjections = 8

    public init(session: Session, budget: ContextBudget) {
        let insights = SessionInsights(session: session)
        let bars = insights.rows.compactMap { row -> Bar? in
            guard row.request.isCompleted, let usage = row.request.usage, let total = usage.effectiveTotal else { return nil }
            return Bar(number: row.number, segments: Self.segments(of: session, usage: usage, total: total))
        }
        self.bars = bars
        turns = Self.markingLongPrompts(in: insights.rows.filter(\.request.isCompleted).map { Turn(row: $0, session: session) })
        instructions = session.instructionsTokens
        toolDefinitions = session.toolDefinitionsTokens
        toolCount = session.toolCount
        outputFormat = session.outputFormatTokens
        contextSize = session.contextSize

        var projections: [Projection] = []
        var crossesWarningAt: Int?
        var crossesCriticalAt: Int?
        var overflowsAt: Int?
        // The counts come from an untrusted producer, so the step may not fit in an `Int`, nor the running total.
        let step = insights.averageTurnGrowth.flatMap { Int(exactly: $0.rounded()) }
        if !session.hasOverflowed, let size = session.contextSize, size > 0, let last = bars.last, let step, step > 0 {
            let warning = budget.warningThreshold * Double(size)
            let critical = budget.criticalThreshold * Double(size)
            var total = last.total
            for number in last.number + 1...last.number + Self.maxProjections {
                let (next, pastMax) = total.addingReportingOverflow(step)
                total = pastMax ? .max : next
                let overflows = pastMax || total > size
                projections.append(Projection(number: number, total: min(total, size), overflows: overflows))
                if crossesWarningAt == nil, Double(total) >= warning, Double(last.total) < warning { crossesWarningAt = number }
                if crossesCriticalAt == nil, Double(total) >= critical, Double(last.total) < critical { crossesCriticalAt = number }
                if overflows {
                    overflowsAt = number
                    break
                }
            }
        }
        self.projections = projections
        projectionStep = projections.isEmpty ? nil : step
        self.crossesWarningAt = crossesWarningAt
        self.crossesCriticalAt = crossesCriticalAt
        self.overflowsAt = overflowsAt
    }
}

extension SessionTimeline {
    /// The session's measured setup parts, each capped by the room the request's response leaves; then the earlier turns,
    /// which hold this prompt and any unmeasured setup; then the response.
    private static func segments(of session: Session, usage: Event.TokenUsage, total: Int) -> [SessionInsights.Segment] {
        let latestResponse = min(usage.output ?? 0, total)
        var left = total - latestResponse
        var segments = SessionInsights.setupSegments(of: session, within: &left)
        segments.append(.init(part: .earlierTurns, tokens: .init(count: left, exactness: usage.exactness)))
        segments.append(.init(part: .latestResponse, tokens: .init(count: latestResponse, exactness: usage.exactness)))
        return segments
    }
}

extension SessionTimeline {
    /// A prompt is long at twice the median of the comparable prompts, and at least 50 tokens. The median is the upper middle,
    /// and needs three prompts. A prompt holding unmeasured setup is not comparable, nor one that is not positive,
    /// as after the host trims the history.
    private static func markingLongPrompts(in turns: [Turn]) -> [Turn] {
        func comparablePrompt(of turn: Turn) -> Int? {
            turn.includesSetup ? nil : turn.prompt.flatMap { $0 > 0 ? $0 : nil }
        }
        let prompts = turns.compactMap(comparablePrompt).sorted()
        guard prompts.count >= 3 else { return turns }
        let median = Double(prompts[prompts.count / 2])
        return turns.map { turn in
            var turn = turn
            if let prompt = comparablePrompt(of: turn), Double(prompt) >= 2 * median, prompt >= 50 {
                turn.isLongPrompt = true
            }
            return turn
        }
    }
}

extension SessionTimeline.Turn {
    init(row: SessionInsights.Row, session: Session) {
        let usage = row.request.usage
        number = row.number
        if row.isSetup, var left = usage?.input {
            // Part by part, each capped, rather than less `setupTokens`: huge parts could overflow their sum.
            _ = SessionInsights.setupSegments(of: session, within: &left)
            prompt = left
        } else {
            prompt = row.addedInput
        }
        response = usage?.output
        includesSetup = row.isSetup && !session.setupMeasured
        exactness = usage?.exactness
    }
}

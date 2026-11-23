/// What the inspector draws for a session: the context after each request, split into what fills it.
public struct SessionTimeline: Sendable, Hashable {
    /// The context after one completed, measured request, bottom to top.
    public struct Bar: Sendable, Hashable {
        /// The request's number, so numbers skip the requests without a bar.
        public let number: Int
        public let segments: [SessionInsights.Segment]
        /// The request's total, which the segments sum to.
        public let total: Int
    }

    /// One completed request in the conversation list. A failed one has no counts.
    public struct Turn: Sendable, Hashable {
        public let number: Int
        /// What the request added: the prompt and the framework's per-turn overhead. For the setup row, its input less
        /// the setup parts known so far. Negative when the host trimmed the history.
        public let prompt: Int?
        public let response: Int?
        /// The setup row while the session's setup is unmeasured, so its prompt may still hold setup.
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
        let completed = insights.rows.filter(\.request.isCompleted)
        bars = completed.compactMap { row in
            guard let usage = row.request.usage, let total = usage.effectiveTotal else { return nil }
            return Bar(number: row.number, segments: Self.segments(of: session, usage: usage, total: total), total: total)
        }
        turns = Self.markingLongPrompts(in: completed.map { Turn(row: $0, session: session) })
        instructions = session.instructionsTokens
        toolDefinitions = session.toolDefinitionsTokens
        toolCount = session.toolCount
        outputFormat = session.outputFormatTokens
        contextSize = session.contextSize

        // The counts come from an untrusted producer, so the step may not fit in an `Int`.
        let step = insights.averageTurnGrowth.flatMap { Int(exactly: $0.rounded()) }
        guard !session.hasOverflowed, let size = session.contextSize, size > 0, let last = bars.last, let step, step > 0 else {
            (projections, projectionStep, crossesWarningAt, crossesCriticalAt, overflowsAt) = ([], nil, nil, nil, nil)
            return
        }
        let projections = Self.projections(from: last, step: step, size: size)
        self.projections = projections
        projectionStep = step
        // A projected total is capped at the size, which every threshold is at or below, so a capped one still reaches them.
        func firstCrossing(of level: ContextBudget.Level) -> Int? {
            guard budget.level(tokens: last.total, contextSize: size) < level else { return nil }
            return projections.first { budget.level(tokens: $0.total, contextSize: size) >= level }?.number
        }
        crossesWarningAt = firstCrossing(of: .warning)
        crossesCriticalAt = firstCrossing(of: .critical)
        overflowsAt = projections.last.flatMap { $0.overflows ? $0.number : nil }
    }
}

extension SessionTimeline {
    /// From the last bar, a step at a time, until a total passes the size; a total that would pass the largest `Int` passes it.
    private static func projections(from last: Bar, step: Int, size: Int) -> [Projection] {
        var projections: [Projection] = []
        var total = last.total
        for number in last.number + 1...last.number + maxProjections {
            let (next, pastMax) = total.addingReportingOverflow(step)
            total = next
            let overflows = pastMax || total > size
            projections.append(Projection(number: number, total: overflows ? size : total, overflows: overflows))
            if overflows { break }
        }
        return projections
    }
}

extension SessionTimeline {
    /// The session's measured setup parts, each capped by the room the request's response leaves; then the earlier turns,
    /// which hold this prompt and any unmeasured setup; then the response.
    private static func segments(of session: Session, usage: Event.TokenUsage, total: Int) -> [SessionInsights.Segment] {
        let latestResponse = min(usage.output ?? 0, total)
        let room = total - latestResponse
        var segments = SessionInsights.setupSegments(of: session, within: room)
        segments.append(.init(part: .earlierTurns, tokens: .init(count: room - segments.tokenCount, exactness: usage.exactness)))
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
        if row.isSetup, let input = usage?.input {
            prompt = input - SessionInsights.setupSegments(of: session, within: input).tokenCount
        } else {
            prompt = row.addedInput
        }
        response = usage?.output
        includesSetup = row.isSetup && !session.setupMeasured
        exactness = usage?.exactness
    }
}

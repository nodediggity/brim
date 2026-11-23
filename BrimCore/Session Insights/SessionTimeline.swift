/// What the inspector draws for a session: the context after each request, split into what fills it.
public struct SessionTimeline: Sendable, Hashable {
    /// The context after one completed, measured request, bottom to top.
    public struct Bar: Sendable, Hashable {
        /// The request's number, so numbers skip the requests without a bar.
        public let number: Int
        public let segments: [SessionInsights.Segment]

        public var total: Int { segments.reduce(0) { $0 + $1.tokens.count } }
    }

    public let bars: [Bar]

    public init(session: Session, budget: ContextBudget) {
        let insights = SessionInsights(session: session)
        bars = insights.rows.compactMap { row in
            guard row.request.isCompleted, let usage = row.request.usage, let total = usage.effectiveTotal else { return nil }
            return Bar(number: row.number, segments: Self.segments(of: session, usage: usage, total: total))
        }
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

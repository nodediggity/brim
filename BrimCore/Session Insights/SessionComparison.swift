/// Two runs side by side: run A the baseline, run B the change. They are compared after the same number of
/// measured requests, so a longer run doesn't look worse for being longer.
public struct SessionComparison: Sendable, Hashable {
    /// The `number`th measured request of each run: the input it read, and B's minus A's.
    public struct Row: Sendable, Hashable {
        public let number: Int
        public let inputA: SessionInsights.Tokens?
        public let inputB: SessionInsights.Tokens?
        /// As exact as the less exact input.
        public let delta: SessionInsights.Tokens?
    }

    public let rows: [Row]
    /// The shorter run's count of measured requests.
    public let comparedRequests: Int

    public init(a: Session, b: Session, budget: ContextBudget) {
        let usagesA = Self.measuredUsages(of: a)
        let usagesB = Self.measuredUsages(of: b)
        rows = (0..<max(usagesA.count, usagesB.count)).map { index in
            Row(number: index + 1, a: usagesA.indices.contains(index) ? usagesA[index] : nil,
                b: usagesB.indices.contains(index) ? usagesB[index] : nil)
        }
        comparedRequests = min(usagesA.count, usagesB.count)
    }
}

extension SessionComparison {
    /// The usage of each request with a total, in the session's request order.
    private static func measuredUsages(of session: Session) -> [Event.TokenUsage] {
        session.requests.compactMap { request in request.usage.flatMap { $0.effectiveTotal == nil ? nil : $0 } }
    }
}

extension SessionComparison.Row {
    init(number: Int, a: Event.TokenUsage?, b: Event.TokenUsage?) {
        self.number = number
        inputA = a?.inputTokens
        inputB = b?.inputTokens
        if let inputA, let inputB {
            delta = SessionInsights.Tokens(count: inputB.count - inputA.count, exactness: min(inputA.exactness, inputB.exactness))
        } else {
            delta = nil
        }
    }
}

extension Event.TokenUsage {
    fileprivate var inputTokens: SessionInsights.Tokens? {
        input.map { SessionInsights.Tokens(count: $0, exactness: exactness) }
    }
}

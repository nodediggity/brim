/// Two runs, A the baseline and B the change, compared after the same number of measured requests.
public struct SessionComparison: Sendable, Hashable {
    /// The `number`th measured request of each run, and B's input minus A's.
    public struct Row: Sendable, Hashable {
        public let number: Int
        public let inputA: SessionInsights.Tokens?
        public let inputB: SessionInsights.Tokens?
        /// As exact as the less exact input.
        public let delta: SessionInsights.Tokens?
    }

    /// One run at the compared request.
    public struct Side: Sendable, Hashable {
        /// The compared request's total, or the session's newest measurement when no request is compared.
        public let context: SessionInsights.Tokens?
        public let contextSize: Int?
        public let fill: Double?
        public let level: ContextBudget.Level
        public let turnsLeft: Int?
        /// Measured or not.
        public let requests: Int
        /// Only when the side describes the whole run.
        public let overflowed: Bool
        /// The run's latest request, when it failed and the side describes the whole run.
        public let failedRequest: Int?
    }

    /// A setup part either run has; the delta counts a part not measured as 0.
    public struct PartChange: Sendable, Hashable {
        public let part: SessionInsights.Part
        public let a: SessionInsights.Tokens?
        public let b: SessionInsights.Tokens?
        public let delta: SessionInsights.Tokens
    }

    /// Every compared request from `from` on differs by the same `perRequest` input tokens, B's minus A's.
    public struct SteadyChange: Sendable, Hashable {
        public let from: Int
        /// As exact as the least exact of those requests' deltas.
        public let perRequest: SessionInsights.Tokens

        public init(from: Int, perRequest: SessionInsights.Tokens) {
            self.from = from
            self.perRequest = perRequest
        }
    }

    /// What the banner says, as data a view can word in any language.
    public struct Banner: Sendable, Hashable {
        /// The banner's sentence.
        public enum Statement: Sendable, Hashable {
            case steadyChange(SteadyChange, a: SessionInsights.Tokens, b: SessionInsights.Tokens)
            case same(SessionInsights.Tokens, after: Int)
            case different(a: SessionInsights.Tokens, b: SessionInsights.Tokens, after: Int)
        }

        /// What the banner adds about the runs' levels.
        public enum Clause: Sendable, Hashable {
            case doesNotRunOut
            case runsOutWhereADidNot
            case staysBelow(ContextBudget.Level)
            case crosses(ContextBudget.Level)
        }

        public let statement: Statement
        public let clause: Clause?
        /// The largest delta, the first on a tie; `nil` when no part changed.
        public let partChange: PartChange?
    }

    public let rows: [Row]
    /// The shorter run's count of measured requests.
    public let comparedRequests: Int
    public let a: Side
    public let b: Side
    /// Instructions, tool definitions and output format, in that order.
    public let partChanges: [PartChange]
    public let steadyChange: SteadyChange?

    /// B's context minus A's, as exact as the less exact of the two.
    public var difference: SessionInsights.Tokens? {
        guard let contextA = a.context, let contextB = b.context else { return nil }
        return contextB.subtracting(contextA)
    }

    /// The difference over A's context, when A's is above 0.
    public var relativeDifference: Double? {
        guard let difference, let contextA = a.context, contextA.count > 0 else { return nil }
        return Double(difference.count) / Double(contextA.count)
    }

    /// None until both runs have a measured request to compare.
    public var banner: Banner? {
        guard comparedRequests > 0, let contextA = a.context, let contextB = b.context else { return nil }
        let difference = contextB.subtracting(contextA)
        let statement: Banner.Statement
        // The steady change explains the difference only when the totals moved the same way; longer responses can outweigh it.
        if let steadyChange, steadyChange.perRequest.count.signum() == difference.count.signum() {
            statement = .steadyChange(steadyChange, a: contextA, b: contextB)
        } else if difference.count == 0 {
            statement = .same(SessionInsights.Tokens(count: contextA.count, exactness: difference.exactness), after: comparedRequests)
        } else {
            statement = .different(a: contextA, b: contextB, after: comparedRequests)
        }
        let largest = partChanges.filter { $0.delta.count != 0 }.max { abs($0.delta.count) < abs($1.delta.count) }
        return Banner(statement: statement, clause: clause, partChange: largest)
    }

    private var clause: Banner.Clause? {
        switch (a.overflowed, b.overflowed) {
        case (true, false): return .doesNotRunOut
        case (false, true): return .runsOutWhereADidNot
        default: break
        }
        guard a.level != b.level, a.level != .unknown, b.level != .unknown else { return nil }
        let higher = max(a.level, b.level)
        let named: ContextBudget.Level = higher >= .critical ? .critical : .warning
        return b.level < a.level ? .staysBelow(named) : .crosses(named)
    }

    public init(a: Session, b: Session, budget: ContextBudget) {
        let measuredA = Self.measuredRows(of: a)
        let measuredB = Self.measuredRows(of: b)
        rows = (0..<max(measuredA.count, measuredB.count)).map { index in
            Row(
                number: index + 1, a: measuredA.indices.contains(index) ? measuredA[index].request.usage : nil,
                b: measuredB.indices.contains(index) ? measuredB[index].request.usage : nil)
        }
        let compared = min(measuredA.count, measuredB.count)
        comparedRequests = compared
        self.a = Side(session: a, measured: measuredA, compared: compared, budget: budget)
        self.b = Side(session: b, measured: measuredB, compared: compared, budget: budget)
        partChanges = Self.partChanges(a: a, b: b)
        steadyChange = Self.steadyChange(in: rows.prefix(compared).map(\.delta))
    }
}

extension SessionComparison {
    private static func measuredRows(of session: Session) -> [SessionInsights.Row] {
        SessionInsights(session: session).rows.filter { $0.total != nil }
    }

    private static func partChanges(a: Session, b: Session) -> [PartChange] {
        let parts = zip(SessionInsights.setupParts(of: a), SessionInsights.setupParts(of: b)).map { ($0.part, $0.tokens, $1.tokens) }
        return parts.compactMap { part, valueA, valueB in
            guard valueA != nil || valueB != nil else { return nil }
            // A measured setup without the part has none of it.
            let countA = valueA ?? (a.setupMeasured ? 0 : nil)
            let countB = valueB ?? (b.setupMeasured ? 0 : nil)
            return PartChange(
                part: part,
                a: countA.map { SessionInsights.Tokens(count: $0, exactness: .counted) },
                b: countB.map { SessionInsights.Tokens(count: $0, exactness: .counted) },
                delta: SessionInsights.Tokens(count: (countB ?? 0) - (countA ?? 0), exactness: .counted))
        }
    }

    private static func steadyChange(in deltas: [SessionInsights.Tokens?]) -> SteadyChange? {
        guard let last = deltas.last ?? nil, last.count != 0 else { return nil }
        let run = deltas.reversed().prefix { $0?.count == last.count }.compactMap { $0 }
        guard run.count >= 2 else { return nil }
        let exactness = run.map(\.exactness).reduce(last.exactness, min)
        return SteadyChange(from: deltas.count - run.count + 1, perRequest: SessionInsights.Tokens(count: last.count, exactness: exactness))
    }
}

extension SessionComparison.Side {
    /// With none compared, the side describes the whole run.
    init(session: Session, measured: [SessionInsights.Row], compared: Int, budget: ContextBudget) {
        let described = compared > 0 ? measured.prefix(compared) : measured[...]
        if compared > 0 {
            context = described.last?.total
        } else {
            context = session.contextMeasurement.map { SessionInsights.Tokens(count: $0.tokens, exactness: $0.exactness) }
        }
        contextSize = session.contextSize
        fill = ContextBudget.fill(tokens: context?.count, contextSize: contextSize)
        overflowed = session.hasOverflowed && described.count == measured.count
        failedRequest = described.count == measured.count ? SessionInsights(session: session).failedRequest : nil
        level = budget.level(tokens: context?.count, contextSize: contextSize, overflowed: overflowed)
        if let context, let contextSize, !overflowed {
            turnsLeft = SessionInsights.turnsLeft(
                in: max(0, contextSize - context.count), averageGrowth: SessionInsights.averageTurnGrowth(of: described))
        } else {
            turnsLeft = nil
        }
        requests = session.requests.count
    }
}

extension SessionComparison.Row {
    init(number: Int, a: Event.TokenUsage?, b: Event.TokenUsage?) {
        self.number = number
        inputA = a?.inputTokens
        inputB = b?.inputTokens
        if let inputA, let inputB {
            delta = inputB.subtracting(inputA)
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

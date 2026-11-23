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

    /// One run at the compared request.
    public struct Side: Sendable, Hashable {
        /// The compared request's total, or the session's newest measurement when no request is compared.
        public let context: SessionInsights.Tokens?
        public let contextSize: Int?
        public let fill: Double?
        public let level: ContextBudget.Level
        /// An estimate at the average growth of the run's turns up to the compared request.
        public let turnsLeft: Int?
        /// All the session's requests, measured or not.
        public let requests: Int
        /// Whether the run overflowed by the compared request: only when the side describes the whole run.
        public let overflowed: Bool
    }

    /// A setup part either run has: each run's tokens, none when that run's setup is not measured,
    /// and B's minus A's, counting not measured as 0. All `counted`.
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
    }

    /// What the banner says, as data a view can word in any language.
    public struct Banner: Sendable, Hashable {
        public enum Statement: Sendable, Hashable {
            /// Every compared request from `from` on reads `perRequest` more input tokens in run B, which ends at `b` instead of `a`.
            case steadyChange(from: Int, perRequest: SessionInsights.Tokens, a: SessionInsights.Tokens, b: SessionInsights.Tokens)
            /// Both runs use `context` tokens after `requests` requests.
            case same(SessionInsights.Tokens, after: Int)
            /// Run B uses `b` tokens after `requests` requests, run A `a`.
            case different(a: SessionInsights.Tokens, b: SessionInsights.Tokens, after: Int)
        }

        public enum Clause: Sendable, Hashable {
            /// Run A overflowed and run B did not.
            case doesNotRunOut
            /// Run B overflowed and run A did not.
            case runsOutWhereADidNot
            /// Run B's level is lower than run A's: below `warning`, or below `critical` when A's was critical or exceeded.
            case staysBelow(ContextBudget.Level)
            /// Run B's level is higher than run A's: `critical` when B's is critical or exceeded, else `warning`.
            case crosses(ContextBudget.Level)
        }

        public let statement: Statement
        public let clause: Clause?
        /// The changed setup part with the largest delta, the first in order on a tie; none when no part changed.
        public let partChange: PartChange?
    }

    public let rows: [Row]
    /// The shorter run's count of measured requests.
    public let comparedRequests: Int
    public let a: Side
    public let b: Side
    /// B's context minus A's, as exact as the less exact of the two.
    public let difference: SessionInsights.Tokens?
    /// The difference over A's context, when A's is above 0.
    public let relativeDifference: Double?
    /// Instructions, tool definitions and output format, in that order.
    public let partChanges: [PartChange]
    public let steadyChange: SteadyChange?

    /// None until both runs have a measured request to compare.
    public var banner: Banner? {
        guard comparedRequests > 0, let contextA = a.context, let contextB = b.context, let difference else { return nil }
        let statement: Banner.Statement
        // The steady change explains the difference only when the totals moved the same way; longer responses can outweigh it.
        if let steadyChange, steadyChange.perRequest.count.signum() == difference.count.signum() {
            statement = .steadyChange(from: steadyChange.from, perRequest: steadyChange.perRequest, a: contextA, b: contextB)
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
            Row(number: index + 1, a: measuredA.indices.contains(index) ? measuredA[index].request.usage : nil,
                b: measuredB.indices.contains(index) ? measuredB[index].request.usage : nil)
        }
        let compared = min(measuredA.count, measuredB.count)
        comparedRequests = compared
        self.a = Side(session: a, measured: measuredA, compared: compared, budget: budget)
        self.b = Side(session: b, measured: measuredB, compared: compared, budget: budget)
        if let contextA = self.a.context, let contextB = self.b.context {
            let difference = contextB.count - contextA.count
            self.difference = SessionInsights.Tokens(count: difference, exactness: min(contextA.exactness, contextB.exactness))
            relativeDifference = contextA.count > 0 ? Double(difference) / Double(contextA.count) : nil
        } else {
            difference = nil
            relativeDifference = nil
        }
        partChanges = Self.partChanges(a: a, b: b)
        steadyChange = Self.steadyChange(in: rows.prefix(compared).map(\.delta))
    }
}

extension SessionComparison {
    /// The insights' rows of the requests with a total, in the session's request order.
    private static func measuredRows(of session: Session) -> [SessionInsights.Row] {
        SessionInsights(session: session).rows.filter { $0.growth != nil }
    }
}

extension SessionComparison {
    private static func partChanges(a: Session, b: Session) -> [PartChange] {
        let parts = [
            (SessionInsights.Part.instructions, a.instructionsTokens, b.instructionsTokens),
            (.toolDefinitions, a.toolDefinitionsTokens, b.toolDefinitionsTokens),
            (.outputFormat, a.outputFormatTokens, b.outputFormatTokens),
        ]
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

    /// The run of equal deltas that ends at the last one, when the last is known and not 0, and the run is at least two long.
    private static func steadyChange(in deltas: [SessionInsights.Tokens?]) -> SteadyChange? {
        guard let last = deltas.last ?? nil, last.count != 0 else { return nil }
        let run = deltas.reversed().prefix { $0?.count == last.count }.compactMap { $0 }
        guard run.count >= 2 else { return nil }
        let exactness = run.map(\.exactness).min() ?? last.exactness
        return SteadyChange(from: deltas.count - run.count + 1, perRequest: SessionInsights.Tokens(count: last.count, exactness: exactness))
    }
}

extension SessionComparison.Side {
    /// `measured` are the run's measured rows, of which the first `compared` are compared; with none compared,
    /// the side describes the whole run.
    init(session: Session, measured: [SessionInsights.Row], compared: Int, budget: ContextBudget) {
        let described = compared > 0 ? measured.prefix(compared) : measured[...]
        if compared > 0, let usage = described.last?.request.usage, let total = usage.effectiveTotal {
            context = SessionInsights.Tokens(count: total, exactness: usage.exactness)
        } else {
            context = session.context.map { SessionInsights.Tokens(count: $0.tokens, exactness: $0.exactness) }
        }
        contextSize = session.contextSize
        fill = ContextBudget.fill(tokens: context?.count, contextSize: contextSize)
        overflowed = session.hasOverflowed && described.count == measured.count
        level = budget.level(tokens: context?.count, contextSize: contextSize, overflowed: overflowed)
        let growths = described.filter { !$0.isSetup }.compactMap(\.growth)
        let average = growths.isEmpty ? 0 : Double(growths.reduce(0, +)) / Double(growths.count)
        if let context, let contextSize, average > 0, !overflowed {
            // The counts come from an untrusted producer, so the estimate may not fit in an `Int`.
            turnsLeft = Int(exactly: (Double(max(0, contextSize - context.count)) / average).rounded(.down))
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

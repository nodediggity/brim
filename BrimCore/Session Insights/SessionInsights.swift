/// What a session's requests did to its context: how each one grew it.
public struct SessionInsights: Sendable, Hashable {
    /// One request of the session and how it grew the context.
    public struct Row: Sendable, Hashable {
        /// From 1, in the session's request order.
        public let number: Int
        public let request: Session.Request
        /// The request's effective total, as exact as its usage; none for a request that is not measured.
        public let total: Tokens?
        /// The first request with a total: its growth is the session's setup (instructions, tools, first turn), not a turn.
        public let isSetup: Bool
        /// The request's total minus the previous measured request's; the whole total for the setup row. Can be negative.
        public let growth: Int?
        /// What the request added before generating: its input minus the previous measured request's total.
        public let addedInput: Int?
    }

    /// A number of tokens and how it was obtained.
    public struct Tokens: Sendable, Hashable {
        public let count: Int
        public let exactness: Event.Exactness

        public init(count: Int, exactness: Event.Exactness) {
            self.count = count
            self.exactness = exactness
        }
    }

    /// One part of the context bar.
    public enum Part: Sendable, Hashable {
        case instructions, toolDefinitions, outputFormat, earlierTurns, latestResponse, free
    }

    public struct Share: Sendable, Hashable {
        public let part: Part
        public let tokens: Tokens

        public init(part: Part, tokens: Tokens) {
            self.part = part
            self.tokens = tokens
        }
    }

    public let rows: [Row]
    /// The turn that grew the context most, the earliest on a tie, once there are two turns to compare.
    public let largestGrowth: Row?
    /// The turns' mean growth.
    public let averageTurnGrowth: Double?
    /// The room left in the context, as exact as the context measurement; 0 once it is full or the session has overflowed.
    public let tokensLeft: Tokens?
    /// An estimate: how many more requests fit at the average growth. None once the session has overflowed,
    /// or when there are too many for an `Int`.
    public let turnsLeft: Int?
    /// The context bar's parts in order, summing to the context size; empty while the context or its size is unknown.
    public let shares: [Share]
    /// The number of the request that ran out of context: the last one that started by the overflow,
    /// since the overflow does not say which.
    public let overflowRequest: Int?

    public init(session: Session) {
        var rows: [Row] = []
        var previousTotal: Int?
        for (index, request) in session.requests.enumerated() {
            let total = request.usage.flatMap { usage in usage.effectiveTotal.map { Tokens(count: $0, exactness: usage.exactness) } }
            rows.append(Row(number: index + 1, request: request, total: total, previousTotal: previousTotal))
            previousTotal = total?.count ?? previousTotal
        }
        self.rows = rows
        let turns = rows.filter(\.isTurn)
        let growths = turns.compactMap(\.growth)
        largestGrowth = growths.count >= 2 ? growths.max().flatMap(growths.firstIndex(of:)).map { turns[$0] } : nil
        let averageTurnGrowth = Self.averageTurnGrowth(of: rows)
        self.averageTurnGrowth = averageTurnGrowth
        let used = Self.usedContext(of: session)
        let tokensLeft = used.map { Tokens(count: $0.size - $0.tokens, exactness: $0.measurement.exactness) }
        self.tokensLeft = tokensLeft
        turnsLeft = session.hasOverflowed ? nil : tokensLeft.flatMap { Self.turnsLeft(in: $0.count, averageGrowth: averageTurnGrowth) }
        shares = used.map { Self.shares(of: session, used: $0) } ?? []
        overflowRequest = session.overflow.flatMap { overflow in
            rows.last { $0.request.startedAt <= overflow.timestamp }?.number
        }
    }
}

extension SessionInsights {
    private typealias UsedContext = (measurement: Session.ContextMeasurement, size: Int, tokens: Int)

    /// The context's newest measurement, its size, and the tokens used: all of them once the session has overflowed,
    /// whatever it last measured.
    private static func usedContext(of session: Session) -> UsedContext? {
        guard let measurement = session.contextMeasurement, let size = session.contextSize else { return nil }
        return (measurement, size, session.hasOverflowed ? size : min(measurement.tokens, size))
    }

    /// The measured setup parts first, each capped by what is left of the context used; then the rest of the context used,
    /// with the latest response apart when the context is the total of the request that completed last; then the free space.
    private static func shares(of session: Session, used: UsedContext) -> [Share] {
        let measurement = used.measurement
        var shares = setupShares(of: session, within: used.tokens)
        let left = used.tokens - shares.tokenCount
        let latest = measurement.basis == .request ? lastCompletedUsage(in: session) : nil
        let latestResponse = latest?.effectiveTotal == measurement.tokens ? min(latest?.output ?? 0, left) : 0
        shares.append(Share(part: .earlierTurns, tokens: Tokens(count: left - latestResponse, exactness: measurement.exactness)))
        if latestResponse > 0 {
            shares.append(Share(part: .latestResponse, tokens: Tokens(count: latestResponse, exactness: measurement.exactness)))
        }
        shares.append(Share(part: .free, tokens: Tokens(count: used.size - used.tokens, exactness: measurement.exactness)))
        return shares
    }

    /// The mean growth of the turns among `rows`, the rows with a growth that are not the setup row.
    static func averageTurnGrowth(of rows: some Collection<Row>) -> Double? {
        let growths = rows.filter(\.isTurn).compactMap(\.growth)
        return growths.isEmpty ? nil : Double(growths.reduce(0, +)) / Double(growths.count)
    }

    /// An estimate of how many more requests fit in `room` at `averageGrowth`: none without a positive average,
    /// or when there are too many for an `Int`, as the counts come from an untrusted producer.
    static func turnsLeft(in room: Int, averageGrowth: Double?) -> Int? {
        guard let averageGrowth, averageGrowth > 0 else { return nil }
        return Int(exactly: (Double(room) / averageGrowth).rounded(.down))
    }

    /// The session's setup parts in order, with its tokens for each, none when not measured.
    static func setupParts(of session: Session) -> [(part: Part, tokens: Int?)] {
        [
            (.instructions, session.instructionsTokens),
            (.toolDefinitions, session.toolDefinitionsTokens),
            (.outputFormat, session.outputFormatTokens),
        ]
    }

    /// The session's measured setup parts in order, each capped by what the parts before it leave of `limit`,
    /// skipping any that comes to 0. Their sum is at most `limit`, however large the parts.
    static func setupShares(of session: Session, within limit: Int) -> [Share] {
        var left = limit
        return setupParts(of: session).compactMap { part, value in
            let tokens = min(value ?? 0, left)
            guard tokens > 0 else { return nil }
            left -= tokens
            return Share(part: part, tokens: Tokens(count: tokens, exactness: .counted))
        }
    }

    /// The usage of the measured request that completed last, whose total a request's measurement of the context would be.
    private static func lastCompletedUsage(in session: Session) -> Event.TokenUsage? {
        session.requests
            .filter { $0.isCompleted && $0.usage?.effectiveTotal != nil }
            .max { ($0.completedAt ?? 0) < ($1.completedAt ?? 0) }?
            .usage
    }
}

extension SessionInsights.Row {
    /// `previousTotal` is the effective total of the last measured request before this one, if any.
    init(number: Int, request: Session.Request, total: SessionInsights.Tokens?, previousTotal: Int?) {
        self.number = number
        self.request = request
        self.total = total
        guard let total else {
            (isSetup, growth, addedInput) = (false, nil, nil)
            return
        }
        isSetup = previousTotal == nil
        growth = total.count - (previousTotal ?? 0)
        if let previousTotal, let input = request.usage?.input {
            addedInput = input - previousTotal
        } else {
            addedInput = nil
        }
    }
}

extension SessionInsights.Row {
    /// A measured request after the setup row.
    var isTurn: Bool { !isSetup && growth != nil }
}

extension SessionInsights.Tokens {
    /// This count minus `other`'s, as exact as the less exact of the two.
    func subtracting(_ other: SessionInsights.Tokens) -> SessionInsights.Tokens {
        SessionInsights.Tokens(count: count - other.count, exactness: min(exactness, other.exactness))
    }
}

extension [SessionInsights.Share] {
    var tokenCount: Int { reduce(0) { $0 + $1.tokens.count } }
}

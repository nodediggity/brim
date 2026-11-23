/// What a session's requests did to its context: how each one grew it.
public struct SessionInsights: Sendable, Hashable {
    /// One request of the session and how it grew the context.
    public struct Row: Sendable, Hashable {
        /// From 1, in the session's request order.
        public let number: Int
        public let request: Session.Request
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

    public struct Segment: Sendable, Hashable {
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
    public let parts: [Segment]
    /// The number of the request that ran out of context: the last one that started by the overflow,
    /// since the overflow does not say which.
    public let overflowRequest: Int?

    public init(session: Session) {
        var rows: [Row] = []
        var previousTotal: Int?
        for (index, request) in session.requests.enumerated() {
            let total = request.usage?.effectiveTotal
            rows.append(Row(number: index + 1, request: request, total: total, previousTotal: previousTotal))
            previousTotal = total ?? previousTotal
        }
        self.rows = rows
        let turns = rows.filter { !$0.isSetup && $0.growth != nil }
        let growths = turns.compactMap(\.growth)
        largestGrowth = growths.count >= 2 ? growths.max().flatMap(growths.firstIndex(of:)).map { turns[$0] } : nil
        averageTurnGrowth = growths.isEmpty ? nil : Double(growths.reduce(0, +)) / Double(growths.count)
        let used = Self.usedContext(of: session)
        tokensLeft = used.map { Tokens(count: $0.size - $0.tokens, exactness: $0.context.exactness) }
        if let tokensLeft, let averageTurnGrowth, averageTurnGrowth > 0, !session.hasOverflowed {
            // The counts come from an untrusted producer, so the estimate may not fit in an `Int`.
            turnsLeft = Int(exactly: (Double(tokensLeft.count) / averageTurnGrowth).rounded(.down))
        } else {
            turnsLeft = nil
        }
        parts = used.map { Self.parts(of: session, used: $0) } ?? []
        overflowRequest = session.overflow.flatMap { overflow in
            rows.last { $0.request.startedAt <= overflow.timestamp }?.number
        }
    }
}

extension SessionInsights {
    private typealias UsedContext = (context: Session.Context, size: Int, tokens: Int)

    /// The context's newest measurement, its size, and the tokens used: all of them once the session has overflowed,
    /// whatever it last measured.
    private static func usedContext(of session: Session) -> UsedContext? {
        guard let context = session.context, let size = session.contextSize else { return nil }
        return (context, size, session.hasOverflowed ? size : min(context.tokens, size))
    }

    /// The measured setup parts first, each capped by what is left of the context used; then the rest of the context used,
    /// with the latest response apart when the context is the total of the request that completed last; then the free space.
    private static func parts(of session: Session, used: UsedContext) -> [Segment] {
        let context = used.context
        var parts = setupSegments(of: session, within: used.tokens)
        let left = used.tokens - parts.tokenCount
        let latest = context.basis == .request ? lastCompletedUsage(in: session) : nil
        let latestResponse = latest?.effectiveTotal == context.tokens ? min(latest?.output ?? 0, left) : 0
        parts.append(Segment(part: .earlierTurns, tokens: Tokens(count: left - latestResponse, exactness: context.exactness)))
        if latestResponse > 0 {
            parts.append(Segment(part: .latestResponse, tokens: Tokens(count: latestResponse, exactness: context.exactness)))
        }
        parts.append(Segment(part: .free, tokens: Tokens(count: used.size - used.tokens, exactness: context.exactness)))
        return parts
    }

    /// The session's measured setup parts in order, each capped by what the parts before it leave of `limit`,
    /// skipping any that comes to 0. Their sum is at most `limit`, however large the parts.
    static func setupSegments(of session: Session, within limit: Int) -> [Segment] {
        var left = limit
        let setup = [
            (Part.instructions, session.instructionsTokens),
            (.toolDefinitions, session.toolDefinitionsTokens),
            (.outputFormat, session.outputFormatTokens),
        ]
        return setup.compactMap { part, value in
            let tokens = min(value ?? 0, left)
            guard tokens > 0 else { return nil }
            left -= tokens
            return Segment(part: part, tokens: Tokens(count: tokens, exactness: .counted))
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
    /// `total` is the request's effective total; `previousTotal` that of the last measured request before it, if any.
    init(number: Int, request: Session.Request, total: Int?, previousTotal: Int?) {
        self.number = number
        self.request = request
        guard let total else {
            (isSetup, growth, addedInput) = (false, nil, nil)
            return
        }
        isSetup = previousTotal == nil
        growth = total - (previousTotal ?? 0)
        if let previousTotal, let input = request.usage?.input {
            addedInput = input - previousTotal
        } else {
            addedInput = nil
        }
    }
}

extension [SessionInsights.Segment] {
    var tokenCount: Int { reduce(0) { $0 + $1.tokens.count } }
}

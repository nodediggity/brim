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

    public let rows: [Row]
    /// The turn that grew the context most, the earliest on a tie, once there are two turns to compare.
    public let largestGrowth: Row?
    /// The turns' mean growth.
    public let averageTurnGrowth: Double?
    /// The room left in the context, as exact as the context measurement; 0 once it is full.
    public let tokensLeft: Tokens?
    /// An estimate: how many more requests fit at the average growth. None once the session has overflowed,
    /// or when there are too many for an `Int`.
    public let turnsLeft: Int?

    public init(session: Session) {
        var rows: [Row] = []
        var previousTotal: Int?
        for (index, request) in session.requests.enumerated() {
            rows.append(Row(number: index + 1, request: request, previousTotal: previousTotal))
            previousTotal = request.usage?.effectiveTotal ?? previousTotal
        }
        self.rows = rows
        let turns = rows.compactMap { row in row.isSetup ? nil : row.growth.map { (row: row, growth: $0) } }
        // `max(by:)` keeps the first of equal elements.
        largestGrowth = turns.count >= 2 ? turns.max { $0.growth < $1.growth }?.row : nil
        averageTurnGrowth = turns.isEmpty ? nil : Double(turns.map(\.growth).reduce(0, +)) / Double(turns.count)
        if let context = session.context, let size = session.contextSize {
            tokensLeft = Tokens(count: max(0, size - context.tokens), exactness: context.exactness)
        } else {
            tokensLeft = nil
        }
        if let tokensLeft, let averageTurnGrowth, averageTurnGrowth > 0, !session.hasOverflowed {
            // The counts come from an untrusted producer, so the estimate may not fit in an `Int`.
            turnsLeft = Int(exactly: (Double(tokensLeft.count) / averageTurnGrowth).rounded(.down))
        } else {
            turnsLeft = nil
        }
    }
}

extension SessionInsights.Row {
    /// `previousTotal` is the total of the last measured request before this one, if any.
    init(number: Int, request: Session.Request, previousTotal: Int?) {
        self.number = number
        self.request = request
        guard let total = request.usage?.effectiveTotal else {
            (isSetup, growth, addedInput) = (false, nil, nil)
            return
        }
        isSetup = previousTotal == nil
        growth = total - (previousTotal ?? 0)
        addedInput = previousTotal.flatMap { previous in request.usage?.input.map { $0 - previous } }
    }
}

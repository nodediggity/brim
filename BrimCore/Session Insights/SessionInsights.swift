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

    public let rows: [Row]

    public init(session: Session) {
        var rows: [Row] = []
        var previousTotal: Int?
        for (index, request) in session.requests.enumerated() {
            rows.append(Row(number: index + 1, request: request, previousTotal: previousTotal))
            previousTotal = request.usage?.effectiveTotal ?? previousTotal
        }
        self.rows = rows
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

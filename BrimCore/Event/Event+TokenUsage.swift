extension Event {
    /// Token counts for one request, and how they were obtained.
    public struct TokenUsage: Sendable, Hashable {
        public var input: Int?
        /// Input tokens served from the prefix cache. Carried, but no derived value uses it.
        public var cached: Int?
        public var output: Int?
        public var total: Int?
        public var exactness: Exactness

        public init(input: Int? = nil, cached: Int? = nil, output: Int? = nil, total: Int? = nil, exactness: Exactness) {
            self.input = input
            self.cached = cached
            self.output = output
            self.total = total
            self.exactness = exactness
        }

        /// `total`, or `input + output` when the producer left `total` out but sent both parts.
        /// `nil` when the sum would overflow, since the counts come from an untrusted producer.
        public var effectiveTotal: Int? {
            if let total { return total }
            guard let input, let output else { return nil }
            let (sum, overflowed) = input.addingReportingOverflow(output)
            return overflowed ? nil : sum
        }
    }
}

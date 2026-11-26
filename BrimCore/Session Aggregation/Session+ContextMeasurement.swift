extension Session {
    /// How many tokens the session's context held, as of one measurement.
    public struct ContextMeasurement: Sendable, Hashable {
        /// What reported the measurement.
        public enum Basis: Sendable, Hashable {
            /// A completed request's token usage.
            case request
            /// A count of the session's transcript.
            case transcript
            /// The count the framework reported when the context overflowed.
            case overflow
        }

        public var tokens: Int
        public var exactness: Event.Exactness
        public var basis: Basis
        public var timestamp: Double

        public init(tokens: Int, exactness: Event.Exactness, basis: Basis, timestamp: Double) {
            self.tokens = tokens
            self.exactness = exactness
            self.basis = basis
            self.timestamp = timestamp
        }
    }
}

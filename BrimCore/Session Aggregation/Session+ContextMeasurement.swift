extension Session {
    /// How many tokens the session's context held, as of one measurement.
    public struct ContextMeasurement: Sendable, Hashable {
        /// What reported the measurement.
        public enum Basis: Sendable, Hashable {
            /// The request's id when it was measured; the request may since be stored under another, with this one as its alias.
            case request(RequestID)
            case transcript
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

        var isRequestBased: Bool {
            if case .request = basis { true } else { false }
        }
    }
}

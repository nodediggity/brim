extension Session {
    /// How many tokens the session's context held, as of one measurement.
    public struct ContextMeasurement: Sendable, Hashable {
        /// What reported the measurement.
        public enum Basis: Sendable, Hashable {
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

        public var isFromARequest: Bool {
            if case .request = basis { true } else { false }
        }
    }
}

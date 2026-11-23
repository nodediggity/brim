extension Session {
    /// The session's context ran out of room. It does not say which request failed: the event carries no request id.
    public struct Overflow: Sendable, Hashable {
        /// The token count the framework reported it needed.
        public var tokenCount: Int?
        public var contextSize: Int?
        public var timestamp: Double

        public init(tokenCount: Int? = nil, contextSize: Int? = nil, timestamp: Double) {
            self.tokenCount = tokenCount
            self.contextSize = contextSize
            self.timestamp = timestamp
        }
    }
}

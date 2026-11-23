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

extension Session.Overflow {
    /// Two sources' records of one session's overflow as one: the merged record only when it alone has the token count,
    /// with a missing context size taken from the other.
    static func folding(_ kept: Self?, _ merged: Self?) -> Self? {
        guard let kept, let merged else { return kept ?? merged }
        var folded = kept.tokenCount == nil && merged.tokenCount != nil ? merged : kept
        folded.contextSize = folded.contextSize ?? kept.contextSize ?? merged.contextSize
        return folded
    }
}

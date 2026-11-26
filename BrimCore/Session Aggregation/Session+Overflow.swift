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

extension Session {
    /// The window the overflow was measured against: the size it reported, else the session's.
    public var overflowWindowSize: Int? {
        overflow.flatMap { $0.contextSize ?? contextSize }
    }

    /// How many tokens the overflowing request needed beyond its window, when it needed more than the window holds.
    public var overflowExcess: Int? {
        guard let needed = overflow?.tokenCount, let size = overflowWindowSize, needed > size else { return nil }
        return needed - size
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

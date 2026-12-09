extension Session {
    /// The session's context ran out of room; the event names no request, so neither does this.
    public struct Overflow: Sendable, Hashable {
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
    /// The size the overflow reported, else the session's.
    public var overflowWindowSize: Int? {
        overflow.flatMap { $0.contextSize ?? contextSize }
    }

    /// `nil` unless the overflow needed more than its window holds.
    public var overflowExcess: Int? {
        guard let needed = overflow?.tokenCount, let size = overflowWindowSize, needed > size else { return nil }
        return needed - size
    }
}

extension Session.Overflow {
    /// Two sources' records of one session's overflow as one: the copy's record only when it alone has the token count,
    /// with a missing context size taken from the other.
    static func folding(_ kept: Self?, _ copy: Self?) -> Self? {
        guard let kept, let copy else { return kept ?? copy }
        var folded = kept.tokenCount == nil && copy.tokenCount != nil ? copy : kept
        folded.contextSize = folded.contextSize ?? kept.contextSize ?? copy.contextSize
        return folded
    }
}

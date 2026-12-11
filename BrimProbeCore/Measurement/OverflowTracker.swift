import Foundation

/// Gives a context overflow to the request it ended.
public struct OverflowTracker: Sendable {
    /// An overflow error as it was thrown.
    public struct Overflow: Hashable, Sendable {
        /// Absent where the error carries no counts.
        public var tokenCount: Int?
        public var contextSize: Int?
        public var at: Date

        public init(tokenCount: Int? = nil, contextSize: Int? = nil, at: Date) {
            self.tokenCount = tokenCount
            self.contextSize = contextSize
            self.at = at
        }
    }

    /// An overflow older than this when a request ends is dropped, not given.
    public let maxAge: TimeInterval
    private var pending: Overflow?

    public init(maxAge: TimeInterval = 5) {
        self.maxAge = maxAge
    }

    /// Keeps the newest overflow, as the framework may throw one again. With no request in flight it can't have ended one.
    public mutating func record(_ overflow: Overflow, requestsInFlight: Int) {
        guard requestsInFlight > 0 else { return }
        pending = overflow
    }

    /// The overflow that ended this request, if any, given once. The error is thrown before the request ends and leaves
    /// usage unchanged, so a request with usage succeeded and leaves it for another; one from before the request started
    /// belongs to another and is dropped, as is one older than `maxAge`, and one thrown after it ended is kept for a later one.
    public mutating func take(requestStartedAt start: Date?, endedAt end: Date, hadUsage: Bool) -> Overflow? {
        guard let overflow = pending, overflow.at <= end else { return nil }
        if end.timeIntervalSince(overflow.at) > maxAge || start.map({ overflow.at < $0 }) == true {
            pending = nil
            return nil
        }
        guard !hadUsage else { return nil }
        pending = nil
        return overflow
    }
}

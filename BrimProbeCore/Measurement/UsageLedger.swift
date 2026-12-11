/// Turns a session's growing usage into each request's.
public struct UsageLedger: Sendable {
    /// The session's usage so far.
    public struct Cumulative: Hashable, Sendable {
        public var input: Int
        public var cached: Int
        public var output: Int

        public init(input: Int = 0, cached: Int = 0, output: Int = 0) {
            self.input = input
            self.cached = cached
            self.output = output
        }
    }

    /// The usage read after a request ended.
    public struct Snapshot: Hashable, Sendable {
        public var usage: Cumulative
        /// How many of the session's requests had ended when `usage` was read.
        public var requestsEnded: Int

        public init(usage: Cumulative, requestsEnded: Int) {
            self.usage = usage
            self.requestsEnded = requestsEnded
        }
    }

    /// A request's usage, or why it has none.
    public enum Reading: Equatable, Sendable {
        case usage(ProbeEvent.Usage)
        /// The request failed: nothing was added.
        case unchanged
        /// The snapshot also holds a later request's usage, so this one's share is unknown.
        case unattributed
    }

    private var last = Cumulative()
    /// Requests since `last` went without usage, so the next usage given holds theirs too.
    private var hasUnattributed = false

    public init() {}

    /// The usage of the session's `request`, counted from 1, from the snapshot read after it ended. Called once per
    /// request, in order. A request's usage is exact only while each snapshot is read before the next request ends.
    public mutating func record(request: Int, _ snapshot: Snapshot) -> Reading {
        let input = snapshot.usage.input - last.input
        let output = snapshot.usage.output - last.output
        // However late the snapshot, nothing added means no request since the last one succeeded.
        guard input != 0 || output != 0 else { return .unchanged }
        guard snapshot.requestsEnded <= request else {
            hasUnattributed = true
            return .unattributed
        }
        let usage = ProbeEvent.Usage(
            input: input, cached: snapshot.usage.cached - last.cached, output: output, total: input + output,
            exactness: hasUnattributed ? .estimated : .exact
        )
        last = snapshot.usage
        hasUnattributed = false
        return .usage(usage)
    }
}

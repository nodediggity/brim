/// How a source is doing, as one value however many upstreams it has.
public enum SourceHealth: Sendable, Hashable {
    /// What is wrong with a source, as data a view can word in any language.
    public enum Problem: Sendable, Hashable {
        /// The file couldn't be read; `reason` is the system's description, already localised.
        case unreadableFile(name: String, reason: String)
        /// `count` lines didn't decode, the first of them numbered `firstLine` from 1.
        case undecodableLines(count: Int, firstLine: Int)
        /// The simulators couldn't be listed; `reason` is the error's description, already localised.
        case simulatorsNotListed(reason: String)
        /// `count` log lines didn't match the format, the latest starting with `last`.
        case unrecognisedLogLines(count: Int, last: String)
        /// Foundation Models log lines keep arriving and none gives an event.
        case logFormatNotUnderstood
    }

    /// Created but not started, or stopped.
    case idle
    /// Producing events, or ready to.
    case running
    /// Lost its upstream and is retrying.
    case reconnecting(attempt: Int)
    /// Running, but seeing input it doesn't understand.
    case degraded(Problem)
    /// Ended on its own.
    case finished
    /// Gave up.
    case failed(Problem)

    /// Reconnecting counts, though it has no problem to describe.
    public var needsAttention: Bool {
        switch self {
        case .reconnecting, .degraded, .failed: true
        case .idle, .running, .finished: false
        }
    }
}

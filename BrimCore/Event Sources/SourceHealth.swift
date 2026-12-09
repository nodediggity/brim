/// How a source is doing, as one value however many upstreams it has.
public enum SourceHealth: Sendable, Hashable {
    /// What is wrong with a source, as data a view can word in any language.
    public enum Problem: Sendable, Hashable {
        /// `reason` is already localised.
        case unreadableFile(name: String, reason: String)
        /// Lines are numbered from 1.
        case undecodableLines(count: Int, firstLine: Int)
        /// `reason` is already localised.
        case simulatorsNotListed(reason: String)
        /// `last` is the start of the latest.
        case unrecognisedLogLines(count: Int, last: String)
        case logFormatNotUnderstood
    }

    case idle
    case running
    case reconnecting(attempt: Int)
    case degraded(Problem)
    case finished
    case failed(Problem)

    /// Reconnecting counts, though it has no problem to describe.
    public var needsAttention: Bool {
        switch self {
        case .reconnecting, .degraded, .failed: true
        case .idle, .running, .finished: false
        }
    }
}

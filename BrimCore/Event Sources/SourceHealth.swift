/// How a source is doing, as one value however many upstreams it has.
public enum SourceHealth: Sendable, Hashable {
    /// What is wrong with a source, as data a view can word in any language.
    public enum Problem: Sendable, Hashable {
        /// The file couldn't be read; `reason` is the system's description, already localised.
        case unreadableFile(name: String, reason: String)
        /// `count` lines didn't decode, the first of them numbered `firstLine` from 1.
        case undecodableLines(count: Int, firstLine: Int)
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
}

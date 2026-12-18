/// How a source is doing, as one value however many upstreams it has.
public enum SourceHealth: Sendable, Hashable {
    /// What is wrong with a source, as data a view can word in any language.
    public enum Problem: Error, Sendable, Hashable {
        /// `reason` is already localised.
        case unreadableFile(name: String, reason: String)
        /// Lines are numbered from 1.
        case undecodableLines(count: Int, firstLine: Int)
        /// `reason` is already localised.
        case simulatorsNotListed(reason: String)
        /// `last` is the start of the latest.
        case unrecognisedLogLines(count: Int, last: String)
        case logFormatNotUnderstood
        /// `app` is the process, else its bundle identifier; `detail` is the probe's own.
        case probeDegraded(app: String?, detail: String?)
        /// `app` is the process, else its bundle identifier; `detail` is the probe's own.
        case probeOff(app: String?, detail: String?)
        case unreadableProbeLines(count: Int)
        case socketPathTooLong(path: String, limit: Int)
        /// `reason` is already localised.
        case socketDirectoryNotCreated(directory: String, reason: String)
        case anotherBrimListening(path: String)
        case socketPathTaken(path: String)
        /// `reason` names the system call, its error and errno.
        case socketNotSetUp(reason: String)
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

/// A source that reads the log with a predicate the user can replace.
public protocol LogPredicateReceiving: EventSource {
    /// `nil` is the built-in predicate; a source already running restarts its streams with the new one.
    func setPredicateOverride(_ override: String?) async
}

extension LogStreamSource: LogPredicateReceiving {}

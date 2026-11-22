/// Folds events, one at a time in arrival order, into sessions.
/// The caller runs the storage policy first.
public struct SessionAggregator: Sendable {
    public init() {}

    /// Applies one event, and returns the key of the session it changed, or `nil` when it changed none.
    public mutating func apply(_ event: Event) -> Session.Key? {
        nil
    }
}

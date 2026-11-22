/// Folds events, one at a time in arrival order, into sessions.
/// The caller runs the storage policy first.
public struct SessionAggregator: Sendable {
    private var sessions: [Session.Key: Session] = [:]

    public init() {}

    /// Applies one event, and returns the key of the session it changed, or `nil` when it changed none.
    @discardableResult
    public mutating func apply(_ event: Event) -> Session.Key? {
        guard let sessionID = event.sessionID else { return nil }

        let key = Session.Key(origin: event.origin, session: sessionID)
        sessions[key, default: Session(key: key, isImplicit: true, startedAt: event.timestamp, lastActivity: event.timestamp)].apply(event)
        return key
    }

    public func session(_ key: Session.Key) -> Session? {
        sessions[key]
    }
}

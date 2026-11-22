/// Folds events, one at a time in arrival order, into sessions.
/// The caller runs the storage policy first.
public struct SessionAggregator: Sendable {
    private var sessions: [Session.Key: Session] = [:]

    public init() {}

    /// Applies one event, and returns the key of the session it changed, or `nil` when it changed none.
    public mutating func apply(_ event: Event) -> Session.Key? {
        guard case let .sessionStarted(payload) = event.payload else { return nil }

        let key = Session.Key(udid: event.origin.udid, pid: event.origin.pid, session: payload.session)
        sessions[key] = Session(
            key: key,
            bundleID: event.origin.bundleID,
            process: event.origin.process,
            sources: [event.source],
            model: payload.model,
            contextSize: payload.contextSize,
            toolCount: payload.toolCount,
            instructionsTokens: payload.instructionsTokens,
            isImplicit: false,
            startedAt: event.timestamp,
            lastActivity: event.timestamp)
        return key
    }

    public func session(_ key: Session.Key) -> Session? {
        sessions[key]
    }
}

/// Folds events, one at a time in arrival order, into sessions.
/// The caller runs the storage policy first.
public struct SessionAggregator: Sendable {
    private var sessions: [Session.Key: Session] = [:]

    public init() {}

    /// Applies one event, and returns the key of the session it changed, or `nil` when it changed none.
    @discardableResult
    public mutating func apply(_ event: Event) -> Session.Key? {
        guard let sessionID = event.sessionID else { return nil }

        let key = Session.Key(udid: event.origin.udid, pid: event.origin.pid, session: sessionID)
        var session: Session
        if let existing = sessions[key] {
            session = existing
        } else if case .sessionStarted = event.payload {
            session = Session(key: key, isImplicit: false, startedAt: event.timestamp, lastActivity: event.timestamp)
        } else {
            return nil
        }

        session.refresh(from: event)
        if case let .sessionStarted(payload) = event.payload {
            session.model = payload.model
            session.contextSize = payload.contextSize
            session.toolCount = payload.toolCount
            session.instructionsTokens = payload.instructionsTokens
        }
        sessions[key] = session
        return key
    }

    public func session(_ key: Session.Key) -> Session? {
        sessions[key]
    }
}

private extension Session {
    mutating func refresh(from event: Event) {
        bundleID = event.origin.bundleID ?? bundleID
        process = event.origin.process ?? process
        sources.insert(event.source)
        lastActivity = max(lastActivity, event.timestamp)
    }
}

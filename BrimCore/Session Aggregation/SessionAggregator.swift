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
        var session = sessions[key] ?? Session(key: key, isImplicit: true, startedAt: event.timestamp, lastActivity: event.timestamp)

        session.refresh(from: event)
        switch event.payload {
        case let .sessionStarted(payload):
            session.isImplicit = false
            session.startedAt = min(session.startedAt, event.timestamp)
            session.model = payload.model ?? session.model
            session.contextSize = payload.contextSize ?? session.contextSize
            session.toolCount = payload.toolCount ?? session.toolCount
            session.instructionsTokens = payload.instructionsTokens ?? session.instructionsTokens
        case .sessionEnded:
            session.endedAt = max(session.endedAt ?? event.timestamp, event.timestamp)
        case let .setupMeasured(payload):
            session.setupMeasured = true
            session.instructionsTokens = payload.instructions ?? session.instructionsTokens
            session.toolDefinitionsTokens = payload.toolDefinitions ?? session.toolDefinitionsTokens
            session.toolCount = payload.toolCount ?? session.toolCount
            session.outputFormatTokens = payload.outputFormat ?? session.outputFormatTokens
        case .requestStarted, .requestCompleted, .transcriptMeasured, .contextExceeded, .probeStatus, .unknown:
            break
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

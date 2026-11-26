import BrimCore

/// A session of a 4096-token context whose newest measurement is `tokens`.
func makeSession(tokens: Int?) -> Session {
    Session(
        key: Session.Key(pid: 100, session: "100-1"), process: "App", contextSize: 4096, toolCount: nil,
        instructionsTokens: nil, toolDefinitionsTokens: nil, outputFormatTokens: nil, setupMeasured: false,
        isImplicit: false, startedAt: 0, lastActivity: 0, requests: [],
        contextMeasurement: tokens.map { Session.ContextMeasurement(tokens: $0, exactness: .counted, basis: .transcript, timestamp: 0) },
        overflow: nil)
}

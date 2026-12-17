import BrimCore

/// A session whose newest context measurement is `tokens`, with the given process name, context size, overflow,
/// requests and setup.
func makeMeasuredSession(
    _ key: Session.Key = Session.Key(pid: 100, session: "100-1"),
    process: String? = nil,
    tokens: Int?,
    exactness: Event.Exactness = .counted,
    basis: Session.ContextMeasurement.Basis = .transcript,
    contextSize: Int? = 4096,
    overflow: Session.Overflow? = nil,
    requests: [Session.Request] = [],
    instructions: Int? = nil,
    toolDefinitions: Int? = nil,
    outputFormat: Int? = nil,
    toolCount: Int? = nil,
    setupMeasured: Bool = false
) -> Session {
    Session(
        key: key,
        process: process,
        contextSize: contextSize,
        toolCount: toolCount,
        instructionsTokens: instructions,
        toolDefinitionsTokens: toolDefinitions,
        outputFormatTokens: outputFormat,
        setupMeasured: setupMeasured,
        isImplicit: false,
        startedAt: 0,
        lastActivity: 0,
        requests: requests,
        contextMeasurement: tokens.map { Session.ContextMeasurement(tokens: $0, exactness: exactness, basis: basis, timestamp: 0) },
        overflow: overflow)
}

/// One completed request per usage, `r1`, `r2` and so on, starting ten milliseconds apart and taking five.
/// `requests` with those numbered in `numbers`, from 1, marked failed.
func failing(_ requests: [Session.Request], _ numbers: Int...) -> [Session.Request] {
    requests.enumerated().map { index, request in
        var request = request
        request.failed = numbers.contains(index + 1)
        return request
    }
}

func makeCompletedRequests(_ usages: [Event.TokenUsage?]) -> [Session.Request] {
    usages.enumerated().map { index, usage in
        let start = Double(10 * (index + 1))
        return Session.Request(id: RequestID(rawValue: "r\(index + 1)"), startedAt: start, completedAt: start + 5, usage: usage)
    }
}

import BrimCore

/// A session whose newest context measurement is `tokens`, with the given process name, context size and overflow.
func makeMeasuredSession(
    _ key: Session.Key = Session.Key(pid: 100, session: "100-1"),
    process: String? = nil,
    tokens: Int?,
    contextSize: Int? = 4096,
    overflow: Session.Overflow? = nil
) -> Session {
    Session(
        key: key,
        process: process,
        contextSize: contextSize,
        isImplicit: false,
        startedAt: 0,
        lastActivity: 0,
        context: tokens.map { Session.Context(tokens: $0, exactness: .counted, basis: .transcript, timestamp: 0) },
        overflow: overflow)
}

/// A session with one completed request per usage, `r1`, `r2` and so on, ten milliseconds apart.
func makeSessionWithRequests(_ usages: [Event.TokenUsage?], contextSize: Int? = 4096) -> Session {
    let requests = usages.enumerated().map { index, usage in
        let start = Double(10 * (index + 1))
        return Session.Request(id: RequestID(rawValue: "r\(index + 1)"), startedAt: start, completedAt: start + 5, usage: usage)
    }
    return Session(key: Session.Key(pid: 100, session: "100-1"), contextSize: contextSize, isImplicit: false, startedAt: 0, lastActivity: 0, requests: requests)
}

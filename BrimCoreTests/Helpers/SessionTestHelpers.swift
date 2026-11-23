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

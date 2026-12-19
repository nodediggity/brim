/// Whether a run passed. Only a run whose every finished request was measured can.
public enum RunVerdict: String, Sendable, Hashable, Codable {
    case passed, overflowed, requestFailed, unmeasured, overLimit

    /// The first reason to fail that applies, in the order of the cases.
    public init(sessions: [Session], limit: ContextLimit?) {
        let finished = sessions.flatMap(\.requests).filter(\.isCompleted)
        let allowed = limit.map { limit in
            sessions.map { session in session.peakContext.map { limit.allows(tokens: $0, of: session.contextSize) } ?? true }
        }
        if sessions.contains(where: \.hasOverflowed) {
            self = .overflowed
        } else if finished.contains(where: \.failed) {
            self = .requestFailed
        } else if finished.isEmpty || finished.contains(where: { $0.usage?.effectiveTotal == nil }) || allowed?.contains(nil) == true {
            self = .unmeasured
        } else if allowed?.contains(false) == true {
            self = .overLimit
        } else {
            self = .passed
        }
    }
}

extension Session {
    /// The most the context was seen to hold, which may be more than it holds now.
    var peakContext: Int? {
        (requests.map { $0.usage?.effectiveTotal } + [contextTokens]).compactMap(\.self).max()
    }
}

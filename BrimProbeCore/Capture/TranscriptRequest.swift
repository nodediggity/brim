import FoundationModels

/// One request's entries in its session's transcript, found by position.
public struct TranscriptRequest: Sendable {
    /// From the request's prompt up to the next prompt.
    public let entries: Slice<Transcript>
    /// Every entry before the next prompt: what the session held once the request ended.
    public let held: Slice<Transcript>
    /// Where the request after it begins.
    public let next: Int

    /// The first request at or after entry `start`. By position rather than the newest prompt: the transcript is read
    /// after the request ended, and by then the next request has usually added its prompt.
    public static func at(_ start: Int, in transcript: Transcript) -> TranscriptRequest? {
        guard start >= transcript.startIndex, start < transcript.endIndex,
            let promptIndex = transcript[start...].firstIndex(where: isPrompt)
        else { return nil }
        let next = transcript[(promptIndex + 1)...].firstIndex(where: isPrompt) ?? transcript.endIndex
        return TranscriptRequest(entries: transcript[promptIndex..<next], held: transcript[..<next], next: next)
    }

    /// Whether the model answered it. A request that completed without one isn't this one: a throwing tool rolls the
    /// transcript back to before its prompt, so the next request's is found instead.
    public var isAnswered: Bool {
        entries.contains(where: Self.isResponse)
    }

    public var callsATool: Bool {
        entries.contains { if case .toolCalls = $0 { true } else { false } }
    }

    /// The responses after its last tool output: what the model's last run wrote.
    public var finalResponses: [Transcript.Entry] {
        entries[finalRunStart...].filter(Self.isResponse)
    }

    /// What the session held without the final responses.
    public var heldBeforeFinalResponses: [Transcript.Entry] {
        Array(held[..<finalRunStart]) + entries[finalRunStart...].filter { !Self.isResponse($0) }
    }

    private var finalRunStart: Int {
        entries.lastIndex { if case .toolOutput = $0 { true } else { false } }.map { $0 + 1 } ?? entries.startIndex
    }

    private static func isPrompt(_ entry: Transcript.Entry) -> Bool {
        if case .prompt = entry { true } else { false }
    }

    private static func isResponse(_ entry: Transcript.Entry) -> Bool {
        if case .response = entry { true } else { false }
    }
}

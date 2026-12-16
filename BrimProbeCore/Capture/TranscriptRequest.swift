import FoundationModels

/// One request's entries in its session's transcript, found by position.
public struct TranscriptRequest {
    /// From the request's prompt up to the next prompt.
    public let entries: ArraySlice<Transcript.Entry>
    /// Every entry before the next prompt: what the session held once the request ended.
    public let held: ArraySlice<Transcript.Entry>
    /// Where the request after it begins.
    public let next: Int

    /// The first request at or after entry `start`. By position rather than the newest prompt: the transcript is read
    /// after the request ended, and by then the next request has usually added its prompt.
    public static func at(_ start: Int, in transcript: Transcript) -> TranscriptRequest? {
        let all = Array(transcript)
        guard start < all.count, let promptIndex = all[start...].firstIndex(where: isPrompt) else { return nil }
        let next = all[(promptIndex + 1)...].firstIndex(where: isPrompt) ?? all.count
        return TranscriptRequest(entries: all[promptIndex..<next], held: all[..<next], next: next)
    }

    public var callsATool: Bool {
        entries.contains { if case .toolCalls = $0 { true } else { false } }
    }

    /// The responses after its last tool output: what the model's last run wrote.
    public var finalResponses: [Transcript.Entry] {
        let lastOutput = entries.lastIndex { if case .toolOutput = $0 { true } else { false } }
        return entries[(lastOutput.map { $0 + 1 } ?? entries.startIndex)...].filter { if case .response = $0 { true } else { false } }
    }

    private static func isPrompt(_ entry: Transcript.Entry) -> Bool {
        if case .prompt = entry { true } else { false }
    }
}

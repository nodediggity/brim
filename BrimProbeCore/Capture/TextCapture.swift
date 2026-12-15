import FoundationModels

/// Reads a request's prompt and response out of its session's transcript.
public enum TextCapture {
    /// Most characters kept per field, so a captured request stays small.
    public static let limit = 4_096

    /// The prompt and responses of the first request at or after entry `start`, and the entry where the request after it
    /// begins, or `start` again when there's no prompt yet. By position rather than the newest prompt: the transcript is read
    /// after the request ended, and by then the next request has usually added its prompt.
    public static func request(in transcript: Transcript, from start: Int) -> (text: ProbeEvent.Text?, next: Int) {
        let entries = Array(transcript)
        guard start < entries.count, let promptIndex = entries[start...].firstIndex(where: isPrompt) else { return (nil, start) }
        let next = entries[(promptIndex + 1)...].firstIndex(where: isPrompt) ?? entries.count
        var prompt: String?
        var responses: [String] = []
        for entry in entries[promptIndex..<next] {
            switch entry {
            case let .prompt(entry): prompt = text(entry.segments)
            case let .response(entry): responses.append(text(entry.segments))
            // Tool calls and their output are the app's data, and the response quotes what matters; reasoning isn't the answer.
            default: break
            }
        }
        return (capturing(prompt: prompt, response: responses.isEmpty ? nil : responses.joined(separator: "\n")), next)
    }

    private static func isPrompt(_ entry: Transcript.Entry) -> Bool {
        if case .prompt = entry { true } else { false }
    }

    private static func text(_ segments: [Transcript.Segment]) -> String {
        segments.map { segment in
            switch segment {
            case let .text(text): text.content
            case let .structure(structure): structure.content.jsonString
            default: ""
            }
        }
        .joined(separator: "\n")
    }

    /// Empty fields are left out; `nil` when both are.
    private static func capturing(prompt: String?, response: String?) -> ProbeEvent.Text? {
        let (prompt, response) = (cut(prompt), cut(response))
        guard prompt.text != nil || response.text != nil else { return nil }
        return ProbeEvent.Text(prompt: prompt.text, response: response.text, truncated: prompt.wasCut || response.wasCut)
    }

    private static func cut(_ text: String?) -> (text: String?, wasCut: Bool) {
        guard let text, !text.isEmpty else { return (nil, false) }
        let kept = text.prefix(limit)
        return (String(kept), kept.endIndex < text.endIndex)
    }
}

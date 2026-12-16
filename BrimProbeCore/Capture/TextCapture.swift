import FoundationModels

/// Reads a request's prompt and response out of its session's transcript.
public enum TextCapture {
    /// Most characters kept per field, so a captured request stays small.
    public static let limit = 4_096

    /// The prompt and responses of the first request at or after entry `start`, and the entry where the request after it
    /// begins, or `start` again when there's no prompt yet.
    public static func request(in transcript: Transcript, from start: Int) -> (text: ProbeEvent.Text?, next: Int) {
        guard let request = TranscriptRequest.at(start, in: transcript) else { return (nil, start) }
        return (text(of: request), request.next)
    }

    /// The request's prompt and responses.
    public static func text(of request: TranscriptRequest) -> ProbeEvent.Text? {
        var prompt: String?
        var responses: [String] = []
        for entry in request.entries {
            switch entry {
            case let .prompt(entry): prompt = text(entry.segments)
            case let .response(entry): responses.append(text(entry.segments))
            // Tool calls and their output are the app's data, and the response quotes what matters; reasoning isn't the answer.
            default: break
            }
        }
        return capturing(prompt: prompt, response: responses.isEmpty ? nil : responses.joined(separator: "\n"))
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

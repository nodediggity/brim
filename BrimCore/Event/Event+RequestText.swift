extension Event {
    /// A request's prompt and response text, carried only when the user has turned text capture on.
    public struct RequestText: Sendable, Hashable {
        /// Most characters kept per field, so a captured request stays small.
        public static let limit = 4096

        public var prompt: String?
        public var response: String?
        /// Whether a field was cut to the limit. Only `true` is ever written to the wire.
        public var truncated: Bool

        public init(prompt: String? = nil, response: String? = nil, truncated: Bool = false) {
            self.prompt = prompt
            self.response = response
            self.truncated = truncated
        }

        /// Cuts each field to `limit` characters, marking the text truncated if it had to.
        /// Empty fields are left out; `nil` when both are.
        public init?(capturing prompt: String?, response: String?, limit: Int = RequestText.limit) {
            precondition(limit > 0, "A capture limit must be positive")
            let prompt = Captured(prompt, limit: limit)
            let response = Captured(response, limit: limit)
            guard prompt.text != nil || response.text != nil else { return nil }

            self.init(
                prompt: prompt.text,
                response: response.text,
                truncated: prompt.wasCut || response.wasCut
            )
        }
    }
}

private struct Captured {
    let text: String?
    let wasCut: Bool

    init(_ text: String?, limit: Int) {
        guard let text, !text.isEmpty else {
            (self.text, wasCut) = (nil, false)
            return
        }
        // Stops at the limit instead of counting every character of a long capture.
        guard let end = text.index(text.startIndex, offsetBy: limit, limitedBy: text.endIndex), end < text.endIndex else {
            (self.text, wasCut) = (text, false)
            return
        }
        (self.text, wasCut) = (String(text[..<end]), true)
    }
}

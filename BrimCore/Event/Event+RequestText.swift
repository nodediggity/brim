extension Event {
    /// A request's prompt and response text, carried only when the user has turned text capture on.
    public struct RequestText: Sendable, Hashable {
        /// Most characters kept per field, so a captured request stays small.
        public static let limit = 4096

        public var prompt: String?
        public var response: String?
        /// Whether a field was cut to the limit.
        public var truncated: Bool

        public init(prompt: String? = nil, response: String? = nil, truncated: Bool = false) {
            self.prompt = prompt
            self.response = response
            self.truncated = truncated
        }

        /// Cuts each field to `limit` characters, marking the text truncated if it had to.
        /// Empty fields are left out; `nil` when both are.
        public init?(capturing prompt: String?, response: String?) {
            let prompt = Self.cut(prompt)
            let response = Self.cut(response)
            guard prompt.text != nil || response.text != nil else { return nil }

            self.init(prompt: prompt.text, response: response.text, truncated: prompt.wasCut || response.wasCut)
        }

        private static func cut(_ text: String?) -> (text: String?, wasCut: Bool) {
            guard let text, !text.isEmpty else { return (nil, false) }
            let kept = text.prefix(limit)
            return (String(kept), kept.endIndex < text.endIndex)
        }
    }
}

extension Event {
    /// The captured text the payload carries; only `request.completed` can carry any.
    /// Setting it on any other payload changes nothing.
    var text: RequestText? {
        get {
            switch payload {
            case let .requestCompleted(completed):
                completed.text
            case .sessionStarted, .sessionEnded, .requestStarted, .transcriptMeasured, .setupMeasured, .contextExceeded, .probeStatus, .unknown:
                nil
            }
        }
        set {
            guard case var .requestCompleted(completed) = payload else { return }
            completed.text = newValue
            payload = .requestCompleted(completed)
        }
    }
}

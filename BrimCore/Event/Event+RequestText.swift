extension Event {
    /// A request's prompt and response text, carried only when the user has turned text capture on.
    public struct RequestText: Sendable, Hashable {
        /// Most characters kept per field, so a captured request stays small.
        public static let limit = 4096

        public var prompt: String?
        public var response: String?
        public var truncated: Bool

        public init(prompt: String? = nil, response: String? = nil, truncated: Bool = false) {
            self.prompt = prompt
            self.response = response
            self.truncated = truncated
        }
    }
}

extension Event {
    /// Only `request.completed` carries text; setting it on any other payload changes nothing.
    var text: RequestText? {
        get {
            switch payload {
            case .requestCompleted(let completed):
                completed.text
            case .sessionStarted, .sessionEnded, .requestStarted, .transcriptMeasured, .setupMeasured, .contextExceeded, .probeStatus, .unknown:
                nil
            }
        }
        set {
            guard case .requestCompleted(var completed) = payload else { return }
            completed.text = newValue
            payload = .requestCompleted(completed)
        }
    }
}

extension Event {
    /// A `respond` or `streamResponse` call began.
    public struct RequestStarted: Sendable, Hashable {
        public static let type = "request.started"

        public var session: SessionID
        public var request: RequestID

        public init(session: SessionID, request: RequestID) {
            self.session = session
            self.request = request
        }
    }

    /// A `respond` or `streamResponse` call ended, successfully or not.
    public struct RequestCompleted: Sendable, Hashable {
        public static let type = "request.completed"

        public var session: SessionID
        public var request: RequestID
        public var usage: TokenUsage?
        public var timing: RequestTiming?
        public var contextSize: Int?
        public var text: RequestText?
        /// Ended with an error other than running out of context, which `context.exceeded` reports.
        public var failed: Bool

        public init(
            session: SessionID, request: RequestID, usage: TokenUsage? = nil, timing: RequestTiming? = nil, contextSize: Int? = nil,
            text: RequestText? = nil, failed: Bool = false
        ) {
            self.session = session
            self.request = request
            self.usage = usage
            self.timing = timing
            self.contextSize = contextSize
            self.text = text
            self.failed = failed
        }
    }

    /// How long a request took, in milliseconds.
    public struct RequestTiming: Sendable, Hashable {
        public var durationMs: Double?
        public var ttftMs: Double?

        public init(durationMs: Double? = nil, ttftMs: Double? = nil) {
            self.durationMs = durationMs
            self.ttftMs = ttftMs
        }
    }
}

extension Session {
    /// One `respond` or `streamResponse` call of the session, folded from its request events.
    public struct Request: Sendable, Hashable {
        public var id: RequestID
        public var startedAt: Double
        public var completedAt: Double?
        public var usage: Event.TokenUsage?
        public var timing: Event.RequestTiming?
        public var text: Event.RequestText?
        /// Every kind of source that reported the request.
        public var sources: Set<Event.SourceKind>

        public init(id: RequestID, startedAt: Double, completedAt: Double? = nil, usage: Event.TokenUsage? = nil, timing: Event.RequestTiming? = nil, text: Event.RequestText? = nil, sources: Set<Event.SourceKind> = []) {
            self.id = id
            self.startedAt = startedAt
            self.completedAt = completedAt
            self.usage = usage
            self.timing = timing
            self.text = text
            self.sources = sources
        }

        public var isCompleted: Bool { completedAt != nil }
    }
}

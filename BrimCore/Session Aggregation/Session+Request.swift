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

extension Session.Request {
    /// One `request.started`'s report of the request.
    init(reporting payload: Event.RequestStarted, at timestamp: Double, from source: Event.SourceKind) {
        self.init(id: payload.request, startedAt: timestamp, sources: [source])
    }

    /// One `request.completed`'s report of the request: it started the duration before it completed.
    init(reporting payload: Event.RequestCompleted, at timestamp: Double, from source: Event.SourceKind) {
        self.init(
            id: payload.request,
            // Durations are accepted as sent, so a negative one must not put the start after the completion.
            startedAt: timestamp - max(payload.timing?.durationMs ?? 0, 0),
            completedAt: timestamp,
            usage: payload.usage,
            timing: payload.timing,
            text: payload.text,
            sources: [source])
    }

    /// Folds a later report of the same request into it.
    mutating func merge(_ report: Session.Request) {
        startedAt = min(startedAt, report.startedAt)
        completedAt = completedAt ?? report.completedAt
        if let offered = report.usage, usage.map({ offered.exactness > $0.exactness }) ?? true {
            usage = offered
        }
        timing = Self.filling(timing, from: report.timing)
        text = text ?? report.text
        sources.formUnion(report.sources)
    }

    private static func filling(_ timing: Event.RequestTiming?, from other: Event.RequestTiming?) -> Event.RequestTiming? {
        guard let timing, let other else { return timing ?? other }
        return Event.RequestTiming(durationMs: timing.durationMs ?? other.durationMs, ttftMs: timing.ttftMs ?? other.ttftMs)
    }
}

extension Session {
    mutating func removeCapturedText() {
        for index in requests.indices {
            requests[index].text = nil
        }
    }
}

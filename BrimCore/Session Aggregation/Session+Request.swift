extension Session {
    /// One `respond` or `streamResponse` call of the session, folded from its request events.
    public struct Request: Sendable, Hashable {
        public var id: RequestID
        public var startedAt: Double
        public var completedAt: Double?
        public var usage: Event.TokenUsage?
        public var timing: Event.RequestTiming?
        public var text: Event.RequestText?
        public var sources: Set<Event.SourceKind>
        /// The completion that reported `usage`; defaults to the request's own when it has one source.
        public var usageOrigin: Origin?

        public init(id: RequestID, startedAt: Double, completedAt: Double? = nil, usage: Event.TokenUsage? = nil, timing: Event.RequestTiming? = nil, text: Event.RequestText? = nil, sources: Set<Event.SourceKind> = [], usageOrigin: Origin? = nil) {
            self.id = id
            self.startedAt = startedAt
            self.completedAt = completedAt
            self.usage = usage
            self.timing = timing
            self.text = text
            self.sources = sources
            self.usageOrigin = usageOrigin ?? Self.origin(of: usage, completedAt: completedAt, sources: sources)
        }

        public var isCompleted: Bool { completedAt != nil }
    }
}

extension Session.Request {
    /// A source's completion of the request.
    public struct Origin: Sendable, Hashable {
        public var source: Event.SourceKind
        public var completedAt: Double

        public init(source: Event.SourceKind, completedAt: Double) {
            self.source = source
            self.completedAt = completedAt
        }
    }

    private static func origin(of usage: Event.TokenUsage?, completedAt: Double?, sources: Set<Event.SourceKind>) -> Origin? {
        guard usage != nil, let completedAt, sources.count == 1, let source = sources.first else { return nil }
        return Origin(source: source, completedAt: completedAt)
    }
}

extension Session.Request {
    init(reporting payload: Event.RequestStarted, at timestamp: Double, from source: Event.SourceKind) {
        self.init(id: payload.request, startedAt: timestamp, sources: [source])
    }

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

    mutating func merge(_ report: Session.Request) {
        startedAt = min(startedAt, report.startedAt)
        completedAt = [completedAt, report.completedAt].compactMap { $0 }.max()
        if let origin = report.usageOrigin, isLaterCompletion(origin) {
            // A source that completes a request again, as each inference of a tool loop does, reports the request as it now stands.
            usage = report.usage
            usageOrigin = origin
            timing = Event.RequestTiming(durationMs: origin.completedAt - startedAt, ttftMs: timing?.ttftMs ?? report.timing?.ttftMs)
        } else {
            if let offered = report.usage, prefers(offered, from: report.usageOrigin) {
                usage = offered
                usageOrigin = report.usageOrigin
            }
            timing = Self.filling(timing, from: report.timing)
        }
        text = text ?? report.text
        sources.formUnion(report.sources)
    }

    /// A more exact usage wins. On a tie one with a total wins, then the log's, since only it reports each inference of a tool loop rather than their sum.
    private func prefers(_ offered: Event.TokenUsage, from origin: Origin?) -> Bool {
        guard let usage else { return true }
        guard offered.exactness == usage.exactness else { return offered.exactness > usage.exactness }
        let offersTotal = offered.effectiveTotal != nil, holdsTotal = usage.effectiveTotal != nil
        guard offersTotal == holdsTotal else { return offersTotal }
        return origin?.source == .log && usageOrigin?.source != .log
    }

    private func isLaterCompletion(_ origin: Origin) -> Bool {
        guard let usageOrigin else { return false }
        return origin.source == usageOrigin.source && origin.completedAt > usageOrigin.completedAt
    }

    private static func filling(_ timing: Event.RequestTiming?, from other: Event.RequestTiming?) -> Event.RequestTiming? {
        guard let timing, let other else { return timing ?? other }
        return Event.RequestTiming(durationMs: timing.durationMs ?? other.durationMs, ttftMs: timing.ttftMs ?? other.ttftMs)
    }
}

extension Session {
    public var hasCapturedText: Bool {
        requests.contains { $0.text != nil }
    }

    mutating func removeCapturedText() {
        for index in requests.indices {
            requests[index].text = nil
        }
    }
}

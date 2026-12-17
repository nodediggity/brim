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
        /// Ended with an error other than running out of context, by any source's report.
        public var failed: Bool = false
        /// The completion that reported `usage`, so a later one from the same source can replace it.
        var usageReport: UsageReport?

        public init(
            id: RequestID, startedAt: Double, completedAt: Double? = nil, usage: Event.TokenUsage? = nil, timing: Event.RequestTiming? = nil,
            text: Event.RequestText? = nil, sources: Set<Event.SourceKind> = []
        ) {
            self.id = id
            self.startedAt = startedAt
            self.completedAt = completedAt
            self.usage = usage
            self.timing = timing
            self.text = text
            self.sources = sources
            self.usageReport = Self.report(of: usage, completedAt: completedAt, sources: sources)
        }

        public var isCompleted: Bool { completedAt != nil }
    }
}

extension Session.Request {
    /// A source's completion of the request.
    struct UsageReport: Sendable, Hashable {
        var source: Event.SourceKind
        var completedAt: Double
    }

    private static func report(of usage: Event.TokenUsage?, completedAt: Double?, sources: Set<Event.SourceKind>) -> UsageReport? {
        guard usage != nil, let completedAt, sources.count == 1, let source = sources.first else { return nil }
        return UsageReport(source: source, completedAt: completedAt)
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
        failed = payload.failed
    }

    mutating func merge(_ report: Session.Request) {
        startedAt = min(startedAt, report.startedAt)
        completedAt = [completedAt, report.completedAt].compactMap { $0 }.max()
        if let offered = report.usageReport, isLater(offered) {
            // A source that completes a request again, as each inference of a tool loop does, reports the request as it now stands.
            usage = report.usage
            usageReport = offered
            timing = Event.RequestTiming(durationMs: offered.completedAt - startedAt, ttftMs: timing?.ttftMs ?? report.timing?.ttftMs)
        } else {
            if let offered = report.usage, prefers(offered, from: report.usageReport) {
                usage = offered
                usageReport = report.usageReport
            }
            timing = Self.filling(timing, from: report.timing)
        }
        text = text ?? report.text
        failed = failed || report.failed
        sources.formUnion(report.sources)
    }

    /// A more exact usage wins. On a tie one with a total wins, then the log's, since only it reports each inference of a tool loop rather than their sum.
    private func prefers(_ offered: Event.TokenUsage, from offeredReport: UsageReport?) -> Bool {
        guard let usage else { return true }
        guard offered.exactness == usage.exactness else { return offered.exactness > usage.exactness }
        let offersTotal = offered.effectiveTotal != nil
        let holdsTotal = usage.effectiveTotal != nil
        guard offersTotal == holdsTotal else { return offersTotal }
        return offeredReport?.source == .log && usageReport?.source != .log
    }

    private func isLater(_ offered: UsageReport) -> Bool {
        guard let usageReport else { return false }
        return offered.source == usageReport.source && offered.completedAt > usageReport.completedAt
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

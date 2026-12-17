import Foundation

/// The readable summary an export writes beside a session's events.
public enum SessionSummary {
    /// Pretty-printed with sorted keys and a trailing newline, so two exports diff cleanly. A field without a value is
    /// left out. Times are ISO 8601 in UTC.
    public static func encoded(
        _ session: Session, foldedKeys: [Session.Key], title: String, device: SimulatorDevice?, budget: ContextBudget, exportedAt: Date
    ) throws -> Data {
        let summary = Summary(session, foldedKeys: foldedKeys, title: title, device: device, budget: budget, exportedAt: exportedAt)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(summary)
        data.append(UInt8(ascii: "\n"))
        return data
    }
}

private struct Summary: Encodable {
    struct App: Encodable {
        var name: String?
        var bundleID: String?
        var pid: Int
    }

    struct Device: Encodable {
        var udid: String?
        var name: String?
        var runtime: String?
    }

    struct Setup: Encodable {
        var instructions: Int?
        var toolDefinitions: Int?
        var toolCount: Int?
        var outputFormat: Int?
        var exactness: RemoteExactness
    }

    struct Overflow: Encodable {
        var request: Int?
        var tokenCount: Int?
        var contextSize: Int?
    }

    struct Request: Encodable {
        var number: Int
        var input: Int?
        var cached: Int?
        var output: Int?
        var total: Int?
        var growth: Int?
        var exactness: RemoteExactness?
        var durationMs: Double?
        var ttftMs: Double?
        var sources: [String]
        var prompt: String?
        var response: String?
        /// Written only when true.
        var failed: Bool?
    }

    var format = "brim-session-summary"
    var version = 1
    var exportedAt: String
    var app: App
    var device: Device
    var session: String
    var mergedSessions: [String]
    var title: String
    var model: String?
    var sources: [String]
    var startedAt: String
    var endedAt: String?
    var contextSize: Int?
    var contextUsed: Int?
    var contextExactness: RemoteExactness?
    var fill: Double?
    var level: String
    var setup: Setup?
    var overflow: Overflow?
    var requests: [Request]
    var capturedText: Bool

    init(_ session: Session, foldedKeys: [Session.Key], title: String, device: SimulatorDevice?, budget: ContextBudget, exportedAt: Date) {
        let insights = SessionInsights(session: session)
        self.exportedAt = exportedAt.formatted(.iso8601)
        app = App(name: session.appName, bundleID: session.bundleID, pid: session.key.processID.pid)
        self.device = Device(udid: session.key.processID.udid, name: device?.name, runtime: device?.runtime.description)
        self.session = session.key.session.rawValue
        mergedSessions = foldedKeys.map(\.session.rawValue).sorted()
        self.title = title
        model = session.model
        sources = Self.names(session.sources)
        startedAt = Self.time(session.startedAt)
        endedAt = session.endedAt.map(Self.time)
        contextSize = session.contextSize
        contextUsed = session.contextTokens
        contextExactness = session.contextMeasurement.map { RemoteExactness($0.exactness) }
        fill = ContextBudget.fill(for: session).map { ($0 * 1_000).rounded() / 1_000 }
        level = Self.name(budget.level(for: session))
        if session.setupMeasured || session.instructionsTokens != nil {
            setup = Setup(
                instructions: session.instructionsTokens, toolDefinitions: session.toolDefinitionsTokens, toolCount: session.toolCount,
                outputFormat: session.outputFormatTokens, exactness: .counted)
        }
        overflow = session.overflow.map {
            Overflow(request: insights.overflowRequest, tokenCount: $0.tokenCount, contextSize: $0.contextSize)
        }
        requests = insights.rows.map { row in
            let request = row.request
            return Request(
                number: row.number, input: request.usage?.input, cached: request.usage?.cached, output: request.usage?.output,
                total: request.usage?.effectiveTotal, growth: row.growth, exactness: request.usage.map { RemoteExactness($0.exactness) },
                durationMs: request.timing?.durationMs, ttftMs: request.timing?.ttftMs, sources: Self.names(request.sources),
                prompt: request.text?.prompt, response: request.text?.response, failed: request.failed ? true : nil)
        }
        capturedText = session.hasCapturedText
    }

    private static func time(_ milliseconds: Double) -> String {
        Date(timeIntervalSince1970: milliseconds / 1_000).formatted(.iso8601)
    }

    private static func names(_ sources: Set<Event.SourceKind>) -> [String] {
        sources.map(\.rawValue).sorted()
    }

    private static func name(_ level: ContextBudget.Level) -> String {
        switch level {
        case .unknown: "unknown"
        case .ok: "ok"
        case .warning: "warning"
        case .critical: "critical"
        case .exceeded: "exceeded"
        }
    }
}

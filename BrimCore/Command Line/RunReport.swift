import Foundation

/// What a finished run shows: its sessions, why it was over and whether it passed.
public struct RunReport: Sendable {
    public let sessions: [Session]
    public let foldedKeys: [Session.Key: [Session.Key]]
    public let device: SimulatorDevice?
    public let ending: RunProgress.Ending
    public let limit: ContextLimit?
    public let verdict: RunVerdict

    public init(progress: RunProgress, ending: RunProgress.Ending, limit: ContextLimit?, device: SimulatorDevice?) {
        sessions = progress.sessions
        foldedKeys = Dictionary(uniqueKeysWithValues: sessions.map { ($0.key, progress.aggregator.foldedKeys(into: $0.key)) })
        self.device = device
        self.ending = ending
        self.limit = limit
        verdict = RunVerdict(sessions: sessions, limit: limit)
    }
}

/// The JSON a run is printed as, which can be saved and compared with another.
public enum RunReportFile {
    private static let format = "brim-run"

    private struct Document: Codable {
        var format = RunReportFile.format
        var version = 1
        var verdict: RunVerdict
        var ended: RunProgress.Ending
        var maxContext: String?
        var sessions: [SessionSummaryDocument]
    }

    public enum Unreadable: Error {
        case notARun
        case newerVersion(Int)
    }

    public static func encoded(_ report: RunReport, exportedAt: Date) throws -> Data {
        let sessions = report.sessions.enumerated().map { index, session in
            SessionSummaryDocument(
                session, foldedKeys: report.foldedKeys[session.key] ?? [], title: "Session \(index + 1)", device: report.device, budget: .default,
                exportedAt: exportedAt)
        }
        return try SessionSummary.encoded(
            Document(verdict: report.verdict, ended: report.ending, maxContext: report.limit?.description, sessions: sessions))
    }

    /// The sessions of a saved run, or the one of an export's summary.
    public static func sessions(in data: Data) throws -> [Session] {
        struct Header: Decodable {
            var format: String
            var version: Int
        }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data), [format, SessionSummary.format].contains(header.format) else {
            throw Unreadable.notARun
        }
        guard header.version == 1 else { throw Unreadable.newerVersion(header.version) }
        do {
            if header.format == SessionSummary.format {
                return [Session(try decoder.decode(SessionSummaryDocument.self, from: data))]
            }
            return try decoder.decode(Document.self, from: data).sessions.map(Session.init)
        } catch {
            throw Unreadable.notARun
        }
    }
}

extension Session {
    /// The session as far as its summary tells, which is enough to compare it. A request's start isn't in the summary.
    init(_ summary: SessionSummaryDocument) {
        let startedAt = (try? Date(summary.startedAt, strategy: .iso8601))?.millisecondsSince1970 ?? 0
        self.init(
            key: Key(udid: summary.device.udid, pid: summary.app.pid, session: SessionID(rawValue: summary.session)),
            bundleID: summary.app.bundleID, process: summary.app.name, sources: Set(summary.sources.map(Event.SourceKind.init(rawValue:))),
            model: summary.model, contextSize: summary.contextSize, toolCount: summary.setup?.toolCount,
            instructionsTokens: summary.setup?.instructions, toolDefinitionsTokens: summary.setup?.toolDefinitions,
            outputFormatTokens: summary.setup?.outputFormat, setupMeasured: summary.setup != nil, isImplicit: false, startedAt: startedAt,
            lastActivity: startedAt, requests: summary.requests.map { Request($0, sessionStartedAt: startedAt) },
            contextMeasurement: summary.contextUsed.map {
                ContextMeasurement(tokens: $0, exactness: summary.contextExactness ?? .estimated, basis: .transcript, timestamp: startedAt)
            },
            overflow: summary.overflow.map { Overflow(tokenCount: $0.tokenCount, contextSize: $0.contextSize, timestamp: startedAt) })
    }
}

extension Session.Request {
    fileprivate init(_ summary: SessionSummaryDocument.Request, sessionStartedAt: Double) {
        let hasUsage = [summary.input, summary.output, summary.total].contains { $0 != nil }
        self.init(
            id: RequestID(rawValue: "\(summary.number)"), startedAt: sessionStartedAt, completedAt: sessionStartedAt + (summary.durationMs ?? 0),
            usage: hasUsage
                ? Event.TokenUsage(
                    input: summary.input, cached: summary.cached, output: summary.output, total: summary.total,
                    exactness: summary.exactness ?? .estimated) : nil,
            timing: Event.RequestTiming(durationMs: summary.durationMs, ttftMs: summary.ttftMs),
            sources: Set(summary.sources.map(Event.SourceKind.init(rawValue:))))
        failed = summary.failed ?? false
    }
}

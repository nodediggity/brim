import Foundation

/// Turns one simulator's `log stream --style ndjson` lines into events, one line at a time.
public struct FoundationModelsLogParser: Sendable {
    public struct Diagnostics: Sendable, Hashable {
        /// Every line given to the parser.
        public var linesRead = 0
        /// Lines that gave at least one event.
        public var linesUsed = 0
        /// `Instrument` messages outside their format, and `PromptCompletion` signposts without both ids.
        public var unrecognisedLines = 0
        /// The start of the latest unrecognised message, at most 200 characters.
        public var lastUnrecognised: String?
        /// Lines naming the Foundation Models subsystem with its `Instrument` or `session` category, read from the
        /// raw text, so they are counted even when a change to the log's format stops them decoding.
        public var modelLinesRead = 0
        /// The model lines that decoded, whether or not they gave events.
        public var modelLinesDecoded = 0
    }

    public private(set) var diagnostics = Diagnostics()
    /// The host Mac's context size, which simulator sessions run against. Preferred, from the next line on,
    /// over the size a process logs, which can be the model's full window rather than a session's.
    public var hostContextSize: Int?
    private let udid: String
    private let bundleIdentifier: @Sendable (String) -> String?
    private var pending: [PendingKey: Pending] = [:]
    private var loggedContextSizes: [Int: Int] = [:]

    private struct PendingKey: Hashable {
        var pid: Int
        var request: RequestID
    }

    private struct Pending {
        var startedAt: Double?
        var firstResponseAt: Double?
    }

    /// Bounds the requests remembered when their processes end before they complete.
    private static let maxPending = 512

    /// - Parameters:
    ///   - udid: The simulator the lines come from, stamped on every event.
    ///   - bundleIdentifier: The bundle identifier for an executable's path, when it can be found.
    public init(udid: String, bundleIdentifier: @escaping @Sendable (String) -> String?) {
        self.udid = udid
        self.bundleIdentifier = bundleIdentifier
    }

    public mutating func parse(line: String) -> [Event] {
        diagnostics.linesRead += 1
        let namesModels = line.contains(Self.foundationModels)
        let isModelLine = namesModels && (line.contains(#""Instrument""#) || line.contains(#""session""#))
        if isModelLine {
            diagnostics.modelLinesRead += 1
        }
        // Every line worth decoding names one of the two subsystems, so most lines are skipped without decoding.
        guard namesModels || line.contains(Self.tokenGenerationCore),
              let entry = try? Self.decoder.decode(LogLine.self, from: Data(line.utf8)),
              let pid = entry.processID,
              let timestamp = entry.timestamp.flatMap(LogTimestamp.milliseconds),
              let message = entry.eventMessage
        else { return [] }
        if isModelLine {
            diagnostics.modelLinesDecoded += 1
        }

        let payloads = switch (entry.subsystem, entry.category) {
        case (Self.foundationModels, "Instrument"): instrumentPayloads(message, at: timestamp, pid: pid)
        case (Self.foundationModels, "session") where entry.signpostName == "PromptCompletion":
            promptCompletionPayloads(message, type: entry.signpostType, at: timestamp, pid: pid)
        case (Self.tokenGenerationCore, _): rememberContextSize(message, pid: pid)
        default: [Event.Payload]()
        }
        guard !payloads.isEmpty else { return [] }
        diagnostics.linesUsed += 1

        let origin = Event.Origin(
            udid: udid, pid: pid,
            bundleID: entry.processImagePath.flatMap(bundleIdentifier),
            process: entry.processImagePath.flatMap { $0.split(separator: "/").last.map(String.init) })
        return payloads.map { Event(timestamp: timestamp, source: .log, origin: origin, payload: $0) }
    }

    private static let decoder = JSONDecoder()
    private static let foundationModels = "com.apple.FoundationModels"
    private static let tokenGenerationCore = "com.apple.tokengenerationcore"

    /// `REQ|RSP,<event id>,<request id>,<turn id>,<session id>::{"event":…,"data":{…}}`; the turn id is the request.
    private mutating func instrumentPayloads(_ message: String, at timestamp: Double, pid: Int) -> [Event.Payload] {
        guard let separator = message.range(of: "::") else { return unrecognised(message) }
        let ids = message[..<separator.lowerBound].split(separator: ",", omittingEmptySubsequences: false)
        guard ids.count == 5, ids[0] == "REQ" || ids[0] == "RSP", !ids[2...].contains(where: \.isEmpty),
              let body = try? Self.decoder.decode(InstrumentBody.self, from: Data(message[separator.upperBound...].utf8))
        else { return unrecognised(message) }
        let session = SessionID(rawValue: String(ids[4]))
        let request = RequestID(rawValue: String(ids[3]))
        let key = PendingKey(pid: pid, request: request)
        let data = body.data ?? [:]

        switch body.event {
        case "request_start":
            return start(key, session: session, at: timestamp)
        case "response_start":
            remember(key) { $0.firstResponseAt = $0.firstResponseAt ?? timestamp }
            return []
        case "response_complete":
            var usage = Event.TokenUsage(
                input: data["consumedTokenCount"]?.count, cached: data["cachedTokenCount"]?.count,
                output: data["generatedTokenCount"]?.count, exactness: .exact)
            usage.total = usage.effectiveTotal
            return [.requestCompleted(complete(key, session: session, usage: usage, at: timestamp))]
        case "response_error":
            let completed = complete(key, session: session, at: timestamp)
            guard let error = data["errorMessage"]?.string, Self.reportsOverflow(error) else { return [.requestCompleted(completed)] }
            return [.contextExceeded(Event.ContextExceeded(session: session, contextSize: completed.contextSize)), .requestCompleted(completed)]
        default:
            return []
        }
    }

    /// `SessionID=<session> RequestID=<request>`, the only per-request data iOS 26 logs.
    private mutating func promptCompletionPayloads(_ message: String, type: String?, at timestamp: Double, pid: Int) -> [Event.Payload] {
        var fields: [Substring: String] = [:]
        for field in message.split(separator: " ") {
            let parts = field.split(separator: "=", maxSplits: 1)
            if parts.count == 2, fields[parts[0]] == nil { fields[parts[0]] = String(parts[1]) }
        }
        guard let session = fields["SessionID"].map(SessionID.init(rawValue:)), let request = fields["RequestID"].map(RequestID.init(rawValue:))
        else { return unrecognised(message) }
        let key = PendingKey(pid: pid, request: request)

        switch type {
        case "begin":
            return start(key, session: session, at: timestamp)
        case "end":
            return [.requestCompleted(complete(key, session: session, at: timestamp))]
        default:
            return []
        }
    }

    /// A start replaces any entry left by an earlier attempt of the same request.
    private mutating func start(_ key: PendingKey, session: SessionID, at timestamp: Double) -> [Event.Payload] {
        remember(key) { $0 = Pending(startedAt: timestamp) }
        return [.requestStarted(Event.RequestStarted(session: session, request: key.request))]
    }

    private mutating func complete(
        _ key: PendingKey, session: SessionID, usage: Event.TokenUsage? = nil, at timestamp: Double
    ) -> Event.RequestCompleted {
        Event.RequestCompleted(
            session: session, request: key.request, usage: usage, timing: finish(key, at: timestamp), contextSize: contextSize(for: key.pid))
    }

    private mutating func unrecognised(_ message: String) -> [Event.Payload] {
        diagnostics.unrecognisedLines += 1
        diagnostics.lastUnrecognised = String(message.prefix(200))
        return []
    }

    private static func reportsOverflow(_ error: String) -> Bool {
        let error = error.lowercased()
        return error.contains("context size") || error.contains("context window")
    }

    /// `Fetched context size: <n>` gives no event; the size is kept for the process's later requests.
    private mutating func rememberContextSize(_ message: String, pid: Int) -> [Event.Payload] {
        let prefix = "Fetched context size: "
        if message.hasPrefix(prefix), let size = Int(message.dropFirst(prefix.count).prefix(while: \.isNumber)), size > 0 {
            loggedContextSizes[pid] = size
        }
        return []
    }

    private func contextSize(for pid: Int) -> Int? {
        hostContextSize.flatMap { $0 > 0 ? $0 : nil } ?? loggedContextSizes[pid]
    }

    private mutating func remember(_ key: PendingKey, _ update: (inout Pending) -> Void) {
        if pending[key] == nil, pending.count >= Self.maxPending,
           let earliest = pending.min(by: { ($0.value.startedAt ?? 0) < ($1.value.startedAt ?? 0) })?.key {
            pending[earliest] = nil
        }
        update(&pending[key, default: Pending()])
    }

    /// The request's timing, or nil when its start wasn't seen.
    private mutating func finish(_ key: PendingKey, at timestamp: Double) -> Event.RequestTiming? {
        guard let entry = pending.removeValue(forKey: key), let start = entry.startedAt else { return nil }
        return Event.RequestTiming(durationMs: timestamp - start, ttftMs: entry.firstResponseAt.map { $0 - start })
    }
}

private struct LogLine: Decodable {
    var timestamp: String?
    var processID: Int?
    var processImagePath: String?
    var subsystem: String?
    var category: String?
    var eventMessage: String?
    var signpostName: String?
    var signpostType: String?
}

private struct InstrumentBody: Decodable {
    var event: String
    var data: [String: LooseValue]?
}

/// A value in an `Instrument` body's data, where the framework logs numbers as strings.
private enum LooseValue: Decodable {
    case string(String)
    case number(Int)
    case other

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let number = try? container.decode(Int.self) {
            self = .number(number)
        } else {
            self = .other
        }
    }

    /// A whole number of zero or more, written as a string or as a JSON number.
    var count: Int? {
        let count: Int? = switch self {
        case let .string(string): Int(string)
        case let .number(number): number
        case .other: nil
        }
        return count.flatMap { $0 >= 0 ? $0 : nil }
    }

    var string: String? {
        if case let .string(string) = self { string } else { nil }
    }
}

import Foundation

/// Turns one simulator's `log stream --style ndjson` lines into events, one line at a time.
public struct FoundationModelsLogParser: Sendable {
    public struct Diagnostics: Sendable, Hashable {
        /// Every line given to the parser.
        public var linesRead = 0
        /// Lines that gave at least one event.
        public var linesUsed = 0
    }

    public private(set) var diagnostics = Diagnostics()
    private let udid: String
    private let bundleIdentifier: @Sendable (String) -> String?

    /// - Parameters:
    ///   - udid: The simulator the lines come from, stamped on every event.
    ///   - bundleIdentifier: The bundle identifier for an executable's path, when it can be found.
    public init(udid: String, bundleIdentifier: @escaping @Sendable (String) -> String?) {
        self.udid = udid
        self.bundleIdentifier = bundleIdentifier
    }

    public mutating func parse(line: String) -> [Event] {
        diagnostics.linesRead += 1
        // Every line worth decoding names one of the two subsystems, so most lines are skipped without decoding.
        guard line.contains(Self.foundationModels) || line.contains(Self.tokenGenerationCore),
              let entry = try? JSONDecoder().decode(LogLine.self, from: Data(line.utf8)),
              let pid = entry.processID,
              let timestamp = entry.timestamp.flatMap(LogTimestamp.milliseconds),
              let message = entry.eventMessage
        else { return [] }

        let origin = Event.Origin(
            udid: udid, pid: pid,
            bundleID: entry.processImagePath.flatMap(bundleIdentifier),
            process: entry.processImagePath.flatMap { $0.split(separator: "/").last.map(String.init) })
        let payloads = switch (entry.subsystem, entry.category) {
        case (Self.foundationModels, "Instrument"): instrumentPayloads(message)
        default: [Event.Payload]()
        }
        if !payloads.isEmpty { diagnostics.linesUsed += 1 }
        return payloads.map { Event(timestamp: timestamp, source: .log, origin: origin, payload: $0) }
    }

    private static let foundationModels = "com.apple.FoundationModels"
    private static let tokenGenerationCore = "com.apple.tokengenerationcore"

    /// `REQ|RSP,<event id>,<request id>,<turn id>,<session id>::{"event":…,"data":{…}}`; the turn id is the request.
    private func instrumentPayloads(_ message: String) -> [Event.Payload] {
        guard let separator = message.range(of: "::") else { return [] }
        let ids = message[..<separator.lowerBound].split(separator: ",", omittingEmptySubsequences: false)
        guard ids.count == 5,
              let body = try? JSONDecoder().decode(InstrumentBody.self, from: Data(message[separator.upperBound...].utf8))
        else { return [] }
        let session = SessionID(rawValue: String(ids[4]))
        let request = RequestID(rawValue: String(ids[3]))

        switch body.event {
        case "request_start":
            return [.requestStarted(Event.RequestStarted(session: session, request: request))]
        default:
            return []
        }
    }
}

private struct LogLine: Decodable {
    var timestamp: String?
    var processID: Int?
    var processImagePath: String?
    var subsystem: String?
    var category: String?
    var eventMessage: String?
}

private struct InstrumentBody: Decodable {
    var event: String
}

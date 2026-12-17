import Foundation

/// Writes the probe's events in Brim's wire format.
public enum ProbeEventEncoder {
    /// One line, ending with `\n`.
    public static func encode(_ event: ProbeEvent) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var line = try encoder.encode(WireEvent(event))
        line.append(UInt8(ascii: "\n"))
        return line
    }
}

private struct WireEvent: Encodable {
    let event: ProbeEvent

    init(_ event: ProbeEvent) {
        self.event = event
    }

    private enum CodingKeys: String, CodingKey {
        case v, ts, source, origin, type, data
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(1, forKey: .v)
        try container.encode(event.time.timeIntervalSince1970 * 1_000, forKey: .ts)
        try container.encode("probe", forKey: .source)
        try container.encode(WireOrigin(event.origin), forKey: .origin)

        switch event.payload {
        case .status(let status):
            try container.encode("probe.status", forKey: .type)
            try container.encode(WireStatus(status), forKey: .data)
        case .sessionStarted(let session, let model, let contextSize):
            try container.encode("session.started", forKey: .type)
            try container.encode(WireSessionStarted(session: session, model: model, contextSize: contextSize), forKey: .data)
        case .requestStarted(let session, let request):
            try container.encode("request.started", forKey: .type)
            try container.encode(WireRequestStarted(session: session, request: request), forKey: .data)
        case .contextExceeded(let session, let tokenCount, let contextSize):
            try container.encode("context.exceeded", forKey: .type)
            try container.encode(WireContextExceeded(session: session, tokenCount: tokenCount, contextSize: contextSize), forKey: .data)
        case .requestCompleted(let completed):
            try container.encode("request.completed", forKey: .type)
            try container.encode(WireRequestCompleted(completed), forKey: .data)
        case .transcriptMeasured(let session, let tokens, let entries):
            try container.encode("transcript.measured", forKey: .type)
            try container.encode(WireTranscriptMeasured(session: session, tokens: tokens, entries: entries), forKey: .data)
        case .setupMeasured(let measured):
            try container.encode("setup.measured", forKey: .type)
            try container.encode(WireSetupMeasured(measured), forKey: .data)
        case .sessionEnded(let session):
            try container.encode("session.ended", forKey: .type)
            try container.encode(WireSessionEnded(session: session), forKey: .data)
        }
    }
}

private struct WireOrigin: Encodable {
    let udid: String?
    let pid: Int
    let bundleID: String?
    let process: String

    init(_ origin: ProbeEvent.Origin) {
        udid = origin.udid
        pid = origin.pid
        bundleID = origin.bundleID
        process = origin.process
    }
}

private struct WireStatus: Encodable {
    let state: String
    let detail: String?
    let runtime: String?
    let dropped: Int?

    init(_ status: ProbeEvent.Status) {
        state = status.state.rawValue
        detail = status.detail
        runtime = status.runtime
        dropped = status.dropped
    }
}

private struct WireSessionStarted: Encodable {
    let session: String
    let model: String
    let contextSize: Int?
}

private struct WireRequestStarted: Encodable {
    let session: String
    let request: String
}

private struct WireContextExceeded: Encodable {
    let session: String
    let tokenCount: Int?
    let contextSize: Int?
}

private struct WireRequestCompleted: Encodable {
    struct Usage: Encodable {
        let input: Int
        let cached: Int
        let output: Int
        let total: Int
        let exactness: String
    }

    struct Timing: Encodable {
        let durationMs: Double
    }

    struct Text: Encodable {
        let prompt: String?
        let response: String?
        /// Written only when `true`, as Brim writes it.
        let truncated: Bool?
    }

    let session: String
    let request: String
    let usage: Usage?
    let timing: Timing
    let contextSize: Int?
    let text: Text?
    /// Written only when `true`, as Brim writes it.
    let failed: Bool?

    init(_ completed: ProbeEvent.RequestCompleted) {
        session = completed.session
        request = completed.request
        usage = completed.usage.map {
            Usage(input: $0.input, cached: $0.cached, output: $0.output, total: $0.total, exactness: $0.exactness.rawValue)
        }
        timing = Timing(durationMs: completed.durationMs)
        contextSize = completed.contextSize
        text = completed.text.map { Text(prompt: $0.prompt, response: $0.response, truncated: $0.truncated ? true : nil) }
        failed = completed.failed ? true : nil
    }
}

private struct WireTranscriptMeasured: Encodable {
    let session: String
    let tokens: Int
    let entries: Int
    let exactness = "counted"
}

private struct WireSetupMeasured: Encodable {
    let session: String
    let instructions: Int?
    let toolDefinitions: Int?
    let toolCount: Int?
    let outputFormat: Int?
    let exactness = "counted"

    init(_ measured: ProbeEvent.SetupMeasured) {
        session = measured.session
        instructions = measured.instructions
        toolDefinitions = measured.toolDefinitions
        toolCount = measured.toolCount
        outputFormat = measured.outputFormat
    }
}

private struct WireSessionEnded: Encodable {
    let session: String
}

import Foundation

/// An event as it is on the wire. The mapper and the encoder share it, so each key is spelt once.
struct RemoteEvent: Codable {
    struct UnsupportedVersion: Swift.Error {
        let version: Int
    }

    /// The only schema version this build reads and writes.
    static let version = 1

    let event: Event

    init(_ event: Event) {
        self.event = event
    }

    private enum CodingKeys: String, CodingKey {
        case v, ts, source, origin, type, data
    }

    /// Reads `v` first, so a line at another version is unsupported even if the rest is malformed.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .v)
        guard version == Self.version else { throw UnsupportedVersion(version: version) }

        let timestamp = try container.decode(Double.self, forKey: .ts)
        let source = try container.decode(String.self, forKey: .source)
        let origin = try container.decode(RemoteOrigin.self, forKey: .origin)
        let type = try container.decode(String.self, forKey: .type)

        func data<Payload: Decodable>(_: Payload.Type) throws -> Payload {
            try container.decode(Payload.self, forKey: .data)
        }

        let payload: Event.Payload
        switch type {
        case Event.SessionStarted.type:
            payload = .sessionStarted(try data(RemoteSessionStarted.self).mapped)
        case Event.SessionEnded.type:
            payload = .sessionEnded(try data(RemoteSessionEnded.self).mapped)
        case Event.RequestStarted.type:
            payload = .requestStarted(try data(RemoteRequestStarted.self).mapped)
        case Event.RequestCompleted.type:
            payload = .requestCompleted(try data(RemoteRequestCompleted.self).mapped)
        case Event.TranscriptMeasured.type:
            payload = .transcriptMeasured(try data(RemoteTranscriptMeasured.self).mapped)
        case Event.SetupMeasured.type:
            payload = .setupMeasured(try data(RemoteSetupMeasured.self).mapped)
        case Event.ContextExceeded.type:
            payload = .contextExceeded(try data(RemoteContextExceeded.self).mapped)
        case Event.ProbeStatus.type:
            payload = .probeStatus(try data(RemoteProbeStatus.self).mapped)
        default:
            payload = .unknown(type: type)
        }

        event = Event(
            timestamp: timestamp,
            source: Event.SourceKind(rawValue: source),
            origin: origin.mapped,
            payload: payload)
    }

    /// An unknown type is written without `data`: its payload was never kept.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.version, forKey: .v)
        try container.encode(event.timestamp, forKey: .ts)
        try container.encode(event.source.rawValue, forKey: .source)
        try container.encode(RemoteOrigin(event.origin), forKey: .origin)
        try container.encode(event.type, forKey: .type)

        switch event.payload {
        case let .sessionStarted(payload):
            try container.encode(RemoteSessionStarted(payload), forKey: .data)
        case let .sessionEnded(payload):
            try container.encode(RemoteSessionEnded(payload), forKey: .data)
        case let .requestStarted(payload):
            try container.encode(RemoteRequestStarted(payload), forKey: .data)
        case let .requestCompleted(payload):
            try container.encode(RemoteRequestCompleted(payload), forKey: .data)
        case let .transcriptMeasured(payload):
            try container.encode(RemoteTranscriptMeasured(payload), forKey: .data)
        case let .setupMeasured(payload):
            try container.encode(RemoteSetupMeasured(payload), forKey: .data)
        case let .contextExceeded(payload):
            try container.encode(RemoteContextExceeded(payload), forKey: .data)
        case let .probeStatus(payload):
            try container.encode(RemoteProbeStatus(payload), forKey: .data)
        case .unknown:
            break
        }
    }
}

private struct RemoteOrigin: Codable {
    let udid: String?
    let pid: Int
    let bundleID: String?
    let process: String?

    init(_ origin: Event.Origin) {
        udid = origin.udid
        pid = origin.pid
        bundleID = origin.bundleID
        process = origin.process
    }

    var mapped: Event.Origin {
        Event.Origin(udid: udid, pid: pid, bundleID: bundleID, process: process)
    }
}

private struct RemoteSessionStarted: Codable {
    let session: String
    let model: String?
    let contextSize: Count?
    let toolCount: Count?
    let instructionsTokens: Count?

    init(_ payload: Event.SessionStarted) {
        session = payload.session.rawValue
        model = payload.model
        contextSize = payload.contextSize.map(Count.init)
        toolCount = payload.toolCount.map(Count.init)
        instructionsTokens = payload.instructionsTokens.map(Count.init)
    }

    var mapped: Event.SessionStarted {
        Event.SessionStarted(session: SessionID(rawValue: session), model: model, contextSize: contextSize?.value, toolCount: toolCount?.value, instructionsTokens: instructionsTokens?.value)
    }
}

private struct RemoteSessionEnded: Codable {
    let session: String

    init(_ payload: Event.SessionEnded) {
        session = payload.session.rawValue
    }

    var mapped: Event.SessionEnded {
        Event.SessionEnded(session: SessionID(rawValue: session))
    }
}

private struct RemoteRequestStarted: Codable {
    let session: String
    let request: String

    init(_ payload: Event.RequestStarted) {
        session = payload.session.rawValue
        request = payload.request.rawValue
    }

    var mapped: Event.RequestStarted {
        Event.RequestStarted(session: SessionID(rawValue: session), request: RequestID(rawValue: request))
    }
}

private struct RemoteRequestCompleted: Codable {
    let session: String
    let request: String
    let usage: RemoteTokenUsage?
    let timing: RemoteRequestTiming?
    let contextSize: Count?
    let text: RemoteRequestText?

    init(_ payload: Event.RequestCompleted) {
        session = payload.session.rawValue
        request = payload.request.rawValue
        usage = payload.usage.map(RemoteTokenUsage.init)
        timing = payload.timing.map(RemoteRequestTiming.init)
        contextSize = payload.contextSize.map(Count.init)
        text = payload.text.flatMap(RemoteRequestText.init)
    }

    var mapped: Event.RequestCompleted {
        Event.RequestCompleted(
            session: SessionID(rawValue: session),
            request: RequestID(rawValue: request),
            usage: usage?.mapped,
            timing: timing?.mapped,
            contextSize: contextSize?.value,
            text: text?.mapped)
    }
}

private struct RemoteTokenUsage: Codable {
    let input: Count?
    let cached: Count?
    let output: Count?
    let total: Count?
    let exactness: RemoteExactness

    init(_ usage: Event.TokenUsage) {
        input = usage.input.map(Count.init)
        cached = usage.cached.map(Count.init)
        output = usage.output.map(Count.init)
        total = usage.total.map(Count.init)
        exactness = RemoteExactness(usage.exactness)
    }

    var mapped: Event.TokenUsage {
        Event.TokenUsage(input: input?.value, cached: cached?.value, output: output?.value, total: total?.value, exactness: exactness.mapped)
    }
}

private struct RemoteRequestTiming: Codable {
    let durationMs: Double?
    let ttftMs: Double?

    init(_ timing: Event.RequestTiming) {
        durationMs = timing.durationMs
        ttftMs = timing.ttftMs
    }

    var mapped: Event.RequestTiming {
        Event.RequestTiming(durationMs: durationMs, ttftMs: ttftMs)
    }
}

private struct RemoteRequestText: Codable {
    let prompt: String?
    let response: String?
    /// Written only when `true`; absent means not truncated.
    let truncated: Bool?

    /// `nil` when there is neither a prompt nor a response: no `text` object is written.
    init?(_ text: Event.RequestText) {
        guard text.prompt != nil || text.response != nil else { return nil }
        prompt = text.prompt
        response = text.response
        truncated = text.truncated ? true : nil
    }

    /// `nil` for a `text` object with neither a prompt nor a response.
    var mapped: Event.RequestText? {
        guard prompt != nil || response != nil else { return nil }
        return Event.RequestText(prompt: prompt, response: response, truncated: truncated ?? false)
    }
}

private struct RemoteTranscriptMeasured: Codable {
    let session: String
    let tokens: Count
    let entries: Count?
    let exactness: RemoteExactness

    init(_ payload: Event.TranscriptMeasured) {
        session = payload.session.rawValue
        tokens = Count(payload.tokens)
        entries = payload.entries.map(Count.init)
        exactness = RemoteExactness(payload.exactness)
    }

    var mapped: Event.TranscriptMeasured {
        Event.TranscriptMeasured(session: SessionID(rawValue: session), tokens: tokens.value, entries: entries?.value, exactness: exactness.mapped)
    }
}

private struct RemoteSetupMeasured: Codable {
    let session: String
    let instructions: Count?
    let toolDefinitions: Count?
    let toolCount: Count?
    let outputFormat: Count?
    let exactness: RemoteExactness

    init(_ payload: Event.SetupMeasured) {
        session = payload.session.rawValue
        instructions = payload.instructions.map(Count.init)
        toolDefinitions = payload.toolDefinitions.map(Count.init)
        toolCount = payload.toolCount.map(Count.init)
        outputFormat = payload.outputFormat.map(Count.init)
        exactness = RemoteExactness(payload.exactness)
    }

    var mapped: Event.SetupMeasured {
        Event.SetupMeasured(
            session: SessionID(rawValue: session),
            instructions: instructions?.value,
            toolDefinitions: toolDefinitions?.value,
            toolCount: toolCount?.value,
            outputFormat: outputFormat?.value,
            exactness: exactness.mapped)
    }
}

private struct RemoteContextExceeded: Codable {
    let session: String?
    let tokenCount: Count?
    let contextSize: Count?

    init(_ payload: Event.ContextExceeded) {
        session = payload.session?.rawValue
        tokenCount = payload.tokenCount.map(Count.init)
        contextSize = payload.contextSize.map(Count.init)
    }

    var mapped: Event.ContextExceeded {
        Event.ContextExceeded(session: session.map(SessionID.init(rawValue:)), tokenCount: tokenCount?.value, contextSize: contextSize?.value)
    }
}

private struct RemoteProbeStatus: Codable {
    /// A closed set: an unknown state makes the line malformed.
    enum State: String, Codable {
        case loaded, hooked, degraded, disabled

        init(_ state: Event.ProbeStatus.State) {
            switch state {
            case .loaded: self = .loaded
            case .hooked: self = .hooked
            case .degraded: self = .degraded
            case .disabled: self = .disabled
            }
        }

        var mapped: Event.ProbeStatus.State {
            switch self {
            case .loaded: .loaded
            case .hooked: .hooked
            case .degraded: .degraded
            case .disabled: .disabled
            }
        }
    }

    let state: State
    let detail: String?
    let runtime: String?
    let dropped: Count?

    init(_ payload: Event.ProbeStatus) {
        state = State(payload.state)
        detail = payload.detail
        runtime = payload.runtime
        dropped = payload.dropped.map(Count.init)
    }

    var mapped: Event.ProbeStatus {
        Event.ProbeStatus(state: state.mapped, detail: detail, runtime: runtime, dropped: dropped?.value)
    }
}

/// A count of tokens or things. A negative value makes the line malformed.
private struct Count: Codable {
    let value: Int

    init(_ value: Int) {
        self.value = value
    }

    init(from decoder: any Decoder) throws {
        value = try decoder.singleValueContainer().decode(Int.self)
        guard value >= 0 else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "negative value"))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// A closed set: an unknown value makes the line malformed.
private enum RemoteExactness: String, Codable {
    case estimated, counted, exact

    init(_ exactness: Event.Exactness) {
        switch exactness {
        case .estimated: self = .estimated
        case .counted: self = .counted
        case .exact: self = .exact
        }
    }

    var mapped: Event.Exactness {
        switch self {
        case .estimated: .estimated
        case .counted: .counted
        case .exact: .exact
        }
    }
}

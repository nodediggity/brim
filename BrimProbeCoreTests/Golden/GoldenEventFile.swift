import BrimProbeCore
import Foundation

/// Reads and writes the probe's events as the lines it sends.
enum GoldenEventFile {
    /// A line that isn't one of the probe's events.
    struct UnreadableLine: Error, CustomStringConvertible {
        let number: Int
        let reason: String

        var description: String { "line \(number): \(reason)" }
    }

    static func read(_ url: URL) throws -> [ProbeEvent] {
        try decode(Data(contentsOf: url))
    }

    static func decode(_ data: Data) throws -> [ProbeEvent] {
        let decoder = JSONDecoder()
        return try data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).enumerated()
            .filter { !$0.element.isEmpty }
            .map { index, line in
                do {
                    return try decoder.decode(DecodedEvent.self, from: Data(line)).event
                } catch {
                    throw UnreadableLine(number: index + 1, reason: "\(error)")
                }
            }
    }

    static func write(_ events: [ProbeEvent], to url: URL) throws {
        try events.reduce(into: Data()) { $0.append(try ProbeEventEncoder.encode($1)) }.write(to: url, options: .atomic)
    }
}

private struct DecodedEvent: Decodable {
    let event: ProbeEvent

    private enum CodingKeys: String, CodingKey {
        case ts, origin, type, data
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        let payload: ProbeEvent.Payload
        switch type {
        case "probe.status":
            let status = try container.decode(Status.self, forKey: .data)
            guard let state = ProbeEvent.Status.State(rawValue: status.state) else {
                throw DecodingError.dataCorruptedError(forKey: .data, in: container, debugDescription: "unknown state \(status.state)")
            }
            payload = .status(.init(state: state, detail: status.detail, runtime: status.runtime, dropped: status.dropped))
        case "session.started":
            let started = try container.decode(SessionStarted.self, forKey: .data)
            payload = .sessionStarted(session: started.session, model: started.model, contextSize: started.contextSize)
        case "request.started":
            let started = try container.decode(RequestStarted.self, forKey: .data)
            payload = .requestStarted(session: started.session, request: started.request)
        case "context.exceeded":
            let exceeded = try container.decode(ContextExceeded.self, forKey: .data)
            payload = .contextExceeded(session: exceeded.session, tokenCount: exceeded.tokenCount, contextSize: exceeded.contextSize)
        case "request.completed":
            payload = .requestCompleted(try container.decode(RequestCompleted.self, forKey: .data).completed())
        case "transcript.measured":
            let measured = try container.decode(TranscriptMeasured.self, forKey: .data)
            payload = .transcriptMeasured(session: measured.session, tokens: measured.tokens, entries: measured.entries)
        case "setup.measured":
            let measured = try container.decode(SetupMeasured.self, forKey: .data)
            payload = .setupMeasured(
                .init(
                    session: measured.session, instructions: measured.instructions, toolDefinitions: measured.toolDefinitions,
                    toolCount: measured.toolCount, outputFormat: measured.outputFormat))
        case "session.ended":
            payload = .sessionEnded(session: try container.decode(SessionEnded.self, forKey: .data).session)
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: container, debugDescription: "unknown type \(type)")
        }
        let origin = try container.decode(Origin.self, forKey: .origin)
        event = ProbeEvent(
            time: Date(timeIntervalSince1970: try container.decode(Double.self, forKey: .ts) / 1_000),
            origin: .init(udid: origin.udid, pid: origin.pid, bundleID: origin.bundleID, process: origin.process),
            payload: payload)
    }

    private struct Origin: Decodable {
        let udid: String?
        let pid: Int
        let bundleID: String?
        let process: String
    }

    private struct Status: Decodable {
        let state: String
        let detail: String?
        let runtime: String?
        let dropped: Int?
    }

    private struct SessionStarted: Decodable {
        let session: String
        let model: String
        let contextSize: Int?
    }

    private struct RequestStarted: Decodable {
        let session: String
        let request: String
    }

    private struct ContextExceeded: Decodable {
        let session: String
        let tokenCount: Int?
        let contextSize: Int?
    }

    private struct RequestCompleted: Decodable {
        struct Usage: Decodable {
            let input: Int
            let cached: Int
            let output: Int
            let total: Int
            let exactness: String
        }

        struct Timing: Decodable {
            let durationMs: Double
        }

        struct Text: Decodable {
            let prompt: String?
            let response: String?
            let truncated: Bool?
        }

        let session: String
        let request: String
        let usage: Usage?
        let timing: Timing
        let contextSize: Int?
        let text: Text?

        func completed() throws -> ProbeEvent.RequestCompleted {
            var decodedUsage: ProbeEvent.Usage?
            if let usage {
                guard let exactness = ProbeEvent.Usage.Exactness(rawValue: usage.exactness) else {
                    throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "unknown exactness \(usage.exactness)"))
                }
                decodedUsage = .init(input: usage.input, cached: usage.cached, output: usage.output, total: usage.total, exactness: exactness)
            }
            return .init(
                session: session, request: request, usage: decodedUsage, durationMs: timing.durationMs, contextSize: contextSize,
                text: text.map { .init(prompt: $0.prompt, response: $0.response, truncated: $0.truncated ?? false) })
        }
    }

    private struct TranscriptMeasured: Decodable {
        let session: String
        let tokens: Int
        let entries: Int
    }

    private struct SetupMeasured: Decodable {
        let session: String
        let instructions: Int?
        let toolDefinitions: Int?
        let toolCount: Int?
        let outputFormat: Int?
    }

    private struct SessionEnded: Decodable {
        let session: String
    }
}

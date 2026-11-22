import Foundation

public final class EventMapper {
    public enum Error: Swift.Error, Equatable {
        case invalidUTF8
        case unsupportedVersion(Int)
        case malformed(String)
    }

    private struct UnsupportedVersion: Swift.Error {
        let version: Int
    }

    private struct Root: Decodable {
        let ts: Double
        let source: String
        let origin: RemoteOrigin
        let payload: Event.Payload

        private enum CodingKeys: String, CodingKey {
            case v, ts, source, origin, type, data
        }

        /// Reads `v` first, so a line at another version is unsupported even if the rest is malformed.
        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let version = try container.decode(Int.self, forKey: .v)
            guard version == Event.currentVersion else { throw UnsupportedVersion(version: version) }

            ts = try container.decode(Double.self, forKey: .ts)
            source = try container.decode(String.self, forKey: .source)
            origin = try container.decode(RemoteOrigin.self, forKey: .origin)
            let type = try container.decode(String.self, forKey: .type)

            func data<Payload: Decodable>(_: Payload.Type) throws -> Payload {
                try container.decode(Payload.self, forKey: .data)
            }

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
        }
    }

    private struct RemoteOrigin: Decodable {
        let udid: String?
        let pid: Int
        let bundleID: String?
        let process: String?

        var mapped: Event.Origin {
            Event.Origin(udid: udid, pid: pid, bundleID: bundleID, process: process)
        }
    }

    private struct RemoteSessionStarted: Decodable {
        let session: String
        let model: String?
        let contextSize: Count?
        let toolCount: Count?
        let instructionsTokens: Count?

        var mapped: Event.SessionStarted {
            Event.SessionStarted(session: SessionID(rawValue: session), model: model, contextSize: contextSize?.value, toolCount: toolCount?.value, instructionsTokens: instructionsTokens?.value)
        }
    }

    private struct RemoteSessionEnded: Decodable {
        let session: String

        var mapped: Event.SessionEnded {
            Event.SessionEnded(session: SessionID(rawValue: session))
        }
    }

    private struct RemoteRequestStarted: Decodable {
        let session: String
        let request: String

        var mapped: Event.RequestStarted {
            Event.RequestStarted(session: SessionID(rawValue: session), request: RequestID(rawValue: request))
        }
    }

    private struct RemoteRequestCompleted: Decodable {
        let session: String
        let request: String
        let usage: RemoteTokenUsage?
        let timing: RemoteRequestTiming?
        let contextSize: Count?
        let text: RemoteRequestText?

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

    private struct RemoteTokenUsage: Decodable {
        let input: Count?
        let cached: Count?
        let output: Count?
        let total: Count?
        let exactness: RemoteExactness

        var mapped: Event.TokenUsage {
            Event.TokenUsage(input: input?.value, cached: cached?.value, output: output?.value, total: total?.value, exactness: exactness.mapped)
        }
    }

    private struct RemoteRequestTiming: Decodable {
        let durationMs: Double?
        let ttftMs: Double?

        var mapped: Event.RequestTiming {
            Event.RequestTiming(durationMs: durationMs, ttftMs: ttftMs)
        }
    }

    private struct RemoteRequestText: Decodable {
        let prompt: String?
        let response: String?
        let truncated: Bool?

        var mapped: Event.RequestText {
            Event.RequestText(prompt: prompt, response: response, truncated: truncated ?? false)
        }
    }

    private struct RemoteTranscriptMeasured: Decodable {
        let session: String
        let tokens: Count
        let entries: Count?
        let exactness: RemoteExactness

        var mapped: Event.TranscriptMeasured {
            Event.TranscriptMeasured(session: SessionID(rawValue: session), tokens: tokens.value, entries: entries?.value, exactness: exactness.mapped)
        }
    }

    private struct RemoteSetupMeasured: Decodable {
        let session: String
        let instructions: Count?
        let toolDefinitions: Count?
        let toolCount: Count?
        let outputFormat: Count?
        let exactness: RemoteExactness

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

    private struct RemoteContextExceeded: Decodable {
        let session: String?
        let tokenCount: Count?
        let contextSize: Count?

        var mapped: Event.ContextExceeded {
            Event.ContextExceeded(session: session.map(SessionID.init(rawValue:)), tokenCount: tokenCount?.value, contextSize: contextSize?.value)
        }
    }

    private struct RemoteProbeStatus: Decodable {
        /// A closed set: an unknown state makes the line malformed.
        enum State: String, Decodable {
            case loaded, hooked, degraded, disabled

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

        var mapped: Event.ProbeStatus {
            Event.ProbeStatus(state: state.mapped, detail: detail, runtime: runtime, dropped: dropped?.value)
        }
    }

    /// A count of tokens or things. A negative value makes the line malformed.
    private struct Count: Decodable {
        let value: Int

        init(from decoder: any Decoder) throws {
            value = try decoder.singleValueContainer().decode(Int.self)
            guard value >= 0 else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "negative value"))
            }
        }
    }

    /// A closed set: an unknown value makes the line malformed.
    private enum RemoteExactness: String, Decodable {
        case estimated, counted, exact

        var mapped: Event.Exactness {
            switch self {
            case .estimated: .estimated
            case .counted: .counted
            case .exact: .exact
            }
        }
    }

    public static func map(_ line: Data) throws(Error) -> Event {
        guard String(data: line, encoding: .utf8) != nil else { throw .invalidUTF8 }

        let root: Root
        do {
            root = try JSONDecoder().decode(Root.self, from: line)
        } catch let error as UnsupportedVersion {
            throw .unsupportedVersion(error.version)
        } catch let error as DecodingError {
            throw .malformed(detail(of: error))
        } catch {
            throw .malformed(String(describing: error))
        }

        return Event(
            version: Event.currentVersion,
            timestamp: root.ts,
            source: Event.SourceKind(rawValue: root.source),
            origin: root.origin.mapped,
            payload: root.payload)
    }

    /// `missing key '<key>' at <path>`, or the decoder's description followed by ` at <path>`.
    /// The path is left out at the top level.
    private static func detail(of error: DecodingError) -> String {
        switch error {
        case let .keyNotFound(key, context):
            return "missing key '\(key.stringValue)'" + location(context.codingPath)
        case let .typeMismatch(_, context), let .valueNotFound(_, context), let .dataCorrupted(context):
            return context.debugDescription + location(context.codingPath)
        @unknown default:
            return String(describing: error)
        }
    }

    private static func location(_ path: [any CodingKey]) -> String {
        path.isEmpty ? "" : " at " + path.map(\.stringValue).joined(separator: ".")
    }
}

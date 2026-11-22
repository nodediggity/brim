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
        let type: String

        private enum CodingKeys: String, CodingKey {
            case v, ts, source, origin, type
        }

        /// Reads `v` first, so a line at another version is unsupported even if the rest is malformed.
        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let version = try container.decode(Int.self, forKey: .v)
            guard version == Event.currentVersion else { throw UnsupportedVersion(version: version) }

            ts = try container.decode(Double.self, forKey: .ts)
            source = try container.decode(String.self, forKey: .source)
            origin = try container.decode(RemoteOrigin.self, forKey: .origin)
            type = try container.decode(String.self, forKey: .type)
        }
    }

    private struct RemoteOrigin: Decodable {
        let udid: String?
        let pid: Int
        let bundleID: String?
        let process: String?

        var model: Event.Origin {
            Event.Origin(udid: udid, pid: pid, bundleID: bundleID, process: process)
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
            origin: root.origin.model,
            payload: .unknown(type: root.type))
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

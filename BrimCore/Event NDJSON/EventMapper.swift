import Foundation

public final class EventMapper {
    public enum Error: Swift.Error, Equatable {
        case invalidUTF8
        case unsupportedVersion(Int)
        case malformed(String)
    }

    private struct Root: Decodable {
        let v: Int
        let ts: Double
        let source: String
        let origin: RemoteOrigin
        let type: String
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
        } catch let error as DecodingError {
            throw .malformed(detail(of: error))
        } catch {
            throw .malformed(String(describing: error))
        }

        return Event(
            version: root.v,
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

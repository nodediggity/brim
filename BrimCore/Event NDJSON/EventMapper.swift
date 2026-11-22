import Foundation

public enum EventMapper {
    public enum Error: Swift.Error, Equatable {
        case invalidUTF8
        case unsupportedVersion(Int)
        case malformed(String)
    }

    public static func map(_ line: Data) throws(Error) -> Event {
        guard String(data: line, encoding: .utf8) != nil else { throw .invalidUTF8 }

        do {
            return try JSONDecoder().decode(RemoteEvent.self, from: line).event
        } catch let error as RemoteEvent.UnsupportedVersion {
            throw .unsupportedVersion(error.version)
        } catch let error as DecodingError {
            throw .malformed(detail(of: error))
        } catch {
            throw .malformed(String(describing: error))
        }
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

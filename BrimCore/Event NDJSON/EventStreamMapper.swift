import Foundation

/// Reads a whole NDJSON file, carrying on past bad lines.
public enum EventStreamMapper {
    /// A line that did not decode, numbered from 1.
    public struct LineError: Sendable, Hashable, CustomStringConvertible {
        public let line: Int
        public let reason: EventMapper.Error

        public init(line: Int, reason: EventMapper.Error) {
            self.line = line
            self.reason = reason
        }

        public var description: String {
            switch reason {
            case .invalidUTF8: "line \(line): invalid UTF-8"
            case let .unsupportedVersion(version): "line \(line): unsupported schema version \(version)"
            case let .malformed(detail): "line \(line): \(detail)"
            }
        }
    }

    /// The events read, and the lines that weren't.
    public struct Decoded: Sendable, Hashable {
        public let events: [Event]
        public let errors: [LineError]

        public init(events: [Event], errors: [LineError]) {
            self.events = events
            self.errors = errors
        }
    }

    /// Lines holding only whitespace are skipped but still counted.
    public static func map(_ ndjson: Data) -> Decoded {
        var events: [Event] = []
        var errors: [LineError] = []

        for (index, line) in ndjson.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).enumerated() {
            guard !line.allSatisfy(whitespace.contains) else { continue }

            do {
                events.append(try EventMapper.map(line))
            } catch {
                errors.append(LineError(line: index + 1, reason: error))
            }
        }

        return Decoded(events: events, errors: errors)
    }

    private static let whitespace: Set<UInt8> = [UInt8(ascii: " "), UInt8(ascii: "\t"), UInt8(ascii: "\r")]
}

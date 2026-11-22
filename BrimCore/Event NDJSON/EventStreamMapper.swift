import Foundation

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

    public struct Decoded: Sendable, Hashable {
        public let events: [Event]
        public let errors: [LineError]

        public init(events: [Event], errors: [LineError]) {
            self.events = events
            self.errors = errors
        }
    }

    /// Splits at every `\n` and decodes each line. Lines holding only whitespace are skipped
    /// but still counted; a bad line becomes an error and decoding carries on.
    public static func map(_ ndjson: Data) -> Decoded {
        var events: [Event] = []
        var errors: [LineError] = []

        for (index, line) in ndjson.split(separator: newline, omittingEmptySubsequences: false).enumerated() {
            guard !line.allSatisfy(whitespace.contains) else { continue }

            do {
                events.append(try EventMapper.map(Data(line)))
            } catch {
                errors.append(LineError(line: index + 1, reason: error))
            }
        }

        return Decoded(events: events, errors: errors)
    }

    private static let newline: UInt8 = 0x0A
    /// Space, tab and carriage return. Line feeds are already split off.
    private static let whitespace: Set<UInt8> = [0x20, 0x09, 0x0D]
}

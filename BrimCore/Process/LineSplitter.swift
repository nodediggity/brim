import Foundation

/// Splits bytes into lines on `\n`, removing one `\r` before it, and decodes each line as UTF-8 with invalid bytes
/// replaced. Only the new bytes are searched, so a long line arriving in many parts isn't scanned again.
struct LineSplitter {
    private var partial = Data()

    mutating func append(_ chunk: Data) -> [String] {
        var lines: [String] = []
        var rest = chunk[...]
        while let newline = rest.firstIndex(of: UInt8(ascii: "\n")) {
            if partial.isEmpty {
                lines.append(Self.line(from: rest[..<newline]))
            } else {
                partial.append(contentsOf: rest[..<newline])
                lines.append(Self.line(from: partial[...]))
                // A new buffer, so one very long line doesn't keep its memory for the stream's life.
                partial = Data()
            }
            rest = rest[rest.index(after: newline)...]
        }
        partial.append(contentsOf: rest)
        return lines
    }

    /// The last line when it had no newline.
    mutating func finish() -> String? {
        defer { partial = Data() }
        return partial.isEmpty ? nil : Self.line(from: partial[...])
    }

    private static func line(from bytes: Data.SubSequence) -> String {
        String(decoding: bytes.last == UInt8(ascii: "\r") ? bytes.dropLast() : bytes, as: UTF8.self)
    }
}

import Foundation

public enum EventEncoder {
    /// One event as a line, without the newline: sorted keys, slashes unescaped, absent values left out.
    public static func encode(_ event: Event) throws -> Data {
        try makeEncoder().encode(RemoteEvent(event))
    }

    /// NDJSON: each event as a line, every line ended by `\n`, including the last.
    public static func encode(_ events: [Event]) throws -> Data {
        let encoder = makeEncoder()
        var ndjson = Data()
        for event in events {
            ndjson.append(try encoder.encode(RemoteEvent(event)))
            ndjson.append(newline)
        }
        return ndjson
    }

    private static let newline: UInt8 = 0x0A

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}

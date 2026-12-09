import Foundation

/// Writes events in the wire format.
public enum EventEncoder {
    /// One line, without its newline.
    public static func encode(_ event: Event) throws -> Data {
        try makeEncoder().encode(RemoteEvent(event))
    }

    /// Every line ends with `\n`, the last included.
    public static func encode(_ events: [Event]) throws -> Data {
        let encoder = makeEncoder()
        var ndjson = Data()
        for event in events {
            ndjson.append(try encoder.encode(RemoteEvent(event)))
            ndjson.append(UInt8(ascii: "\n"))
        }
        return ndjson
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}

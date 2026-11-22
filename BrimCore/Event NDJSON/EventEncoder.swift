import Foundation

public enum EventEncoder {
    /// One event as a line, without the newline: sorted keys, slashes unescaped, absent values left out.
    public static func encode(_ event: Event) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(RemoteEvent(event))
    }
}

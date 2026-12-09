/// What a source saw: the envelope every event type shares.
public struct Event: Sendable, Hashable {
    /// Milliseconds since the Unix epoch; may be fractional.
    public var timestamp: Double
    public var source: SourceKind
    public var origin: Origin
    public var payload: Payload

    public init(timestamp: Double, source: SourceKind, origin: Origin, payload: Payload) {
        self.timestamp = timestamp
        self.source = source
        self.origin = origin
        self.payload = payload
    }

    public var type: String { payload.type }

    public var sessionID: SessionID? { payload.sessionID }
}

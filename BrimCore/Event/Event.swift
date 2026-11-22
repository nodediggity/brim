/// What a source saw, reported as one value: the envelope every event type shares.
public struct Event: Sendable, Hashable {
    /// The only schema version this build understands.
    public static let currentVersion = 1

    public var version: Int
    /// When the event happened, in milliseconds since the Unix epoch. May be fractional.
    public var timestamp: Double
    public var source: SourceKind
    /// The process the event is about.
    public var origin: Origin
    public var payload: Payload

    public init(version: Int = Event.currentVersion, timestamp: Double, source: SourceKind, origin: Origin, payload: Payload) {
        self.version = version
        self.timestamp = timestamp
        self.source = source
        self.origin = origin
        self.payload = payload
    }

    public var type: String { payload.type }

    /// The session the event belongs to, when its payload names one.
    public var sessionID: SessionID? { payload.sessionID }
}

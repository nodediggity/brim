extension Event {
    /// Which kind of source produced an event; an open set, so any value is kept.
    public struct SourceKind: RawRepresentable, Sendable, Hashable {
        public let rawValue: String

        public init(rawValue: String) { self.rawValue = rawValue }

        public static let probe = SourceKind(rawValue: "probe")
        public static let log = SourceKind(rawValue: "log")
        public static let trace = SourceKind(rawValue: "trace")
    }
}

extension Event {
    /// Which kind of source produced an event. An open set: any value is kept as it is.
    public struct SourceKind: RawRepresentable, Sendable, Hashable {
        public let rawValue: String

        public init(rawValue: String) { self.rawValue = rawValue }

        /// The probe injected into the app under test.
        public static let probe = SourceKind(rawValue: "probe")
        /// The unified log.
        public static let log = SourceKind(rawValue: "log")
        /// The bundled demo file, or a replayed export.
        public static let demo = SourceKind(rawValue: "demo")
        /// Reserved for an Instruments trace import.
        public static let trace = SourceKind(rawValue: "trace")
    }
}

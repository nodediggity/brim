/// One language model session of one app process, as the aggregator has folded it from events.
public struct Session: Sendable, Hashable {
    /// Identifies a session: session ids are unique only within the process that created them.
    public struct Key: Sendable, Hashable {
        /// The simulator's UDID; absent for a process on the Mac itself.
        public var udid: String?
        public var pid: Int
        public var session: SessionID

        public init(udid: String? = nil, pid: Int, session: SessionID) {
            self.udid = udid
            self.pid = pid
            self.session = session
        }
    }
}

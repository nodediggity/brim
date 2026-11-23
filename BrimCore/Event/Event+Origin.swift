extension Event {
    /// The process an event is about. `udid` and `pid` identify it.
    public struct Origin: Sendable, Hashable {
        /// The simulator's UDID; absent for a process on the Mac itself.
        public var udid: String?
        public var pid: Int
        public var bundleID: String?
        /// The executable's name.
        public var process: String?

        public init(udid: String? = nil, pid: Int, bundleID: String? = nil, process: String? = nil) {
            self.udid = udid
            self.pid = pid
            self.bundleID = bundleID
            self.process = process
        }

        public var processID: ProcessID {
            ProcessID(udid: udid, pid: pid)
        }
    }
}

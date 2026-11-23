/// Identifies a language model session, unique within the process that created it.
public struct SessionID: RawRepresentable, Sendable, Hashable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.init(rawValue: value) }
}

/// Identifies one request within a session.
public struct RequestID: RawRepresentable, Sendable, Hashable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.init(rawValue: value) }
}

/// Identifies an app process: its pid on a simulator, or on the Mac itself.
public struct ProcessID: Sendable, Hashable {
    /// The simulator's UDID; absent for a process on the Mac itself.
    public var udid: String?
    public var pid: Int

    public init(udid: String? = nil, pid: Int) {
        self.udid = udid
        self.pid = pid
    }
}

extension ProcessID: CustomStringConvertible {
    /// `<udid or "host">/<pid>`.
    public var description: String {
        "\(udid ?? Self.hostLabel)/\(pid)"
    }

    /// Stands in for the udid of a process on the Mac.
    static let hostLabel = "host"
}

extension SessionID {
    /// The session of a process that an event names none for: `<pid>-implicit`.
    static func implicit(of process: ProcessID) -> SessionID {
        SessionID(rawValue: "\(process.pid)-implicit")
    }
}

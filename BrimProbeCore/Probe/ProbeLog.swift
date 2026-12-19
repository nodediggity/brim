import os

/// Where the probe writes its log lines, which carry no app text.
public protocol ProbeLog: Sendable {
    func notice(_ line: String)
    /// A line only for following the probe closely.
    func debug(_ line: String)
    /// A line for something that went wrong in the probe's measuring.
    func error(_ line: String)
}

/// The probe's lines in the unified log, under `bar.brim.probe`.
public struct SystemProbeLog: ProbeLog {
    private let logger = Logger(subsystem: "bar.brim.probe", category: "probe")

    public init() {}

    public func notice(_ line: String) {
        logger.notice("\(line, privacy: .public)")
    }

    public func debug(_ line: String) {
        logger.debug("\(line, privacy: .public)")
    }

    public func error(_ line: String) {
        logger.error("\(line, privacy: .public)")
    }
}

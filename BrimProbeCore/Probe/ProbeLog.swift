import os

/// Where the probe writes its log lines, which carry no app text.
public protocol ProbeLog: Sendable {
    func notice(_ line: String)
}

/// The probe's lines in the unified log, under `sh.brim.probe`.
public struct SystemProbeLog: ProbeLog {
    private let logger = Logger(subsystem: "sh.brim.probe", category: "probe")

    public init() {}

    public func notice(_ line: String) {
        logger.notice("\(line, privacy: .public)")
    }
}

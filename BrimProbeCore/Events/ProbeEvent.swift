import Foundation

/// An event the probe sends to Brim.
public struct ProbeEvent: Sendable, Equatable {
    public var time: Date
    public var origin: Origin
    public var payload: Payload

    public init(time: Date, origin: Origin, payload: Payload) {
        self.time = time
        self.origin = origin
        self.payload = payload
    }
}

extension ProbeEvent {
    /// The process the probe runs in.
    public struct Origin: Sendable, Equatable, Encodable {
        public var udid: String?
        public var pid: Int
        public var bundleID: String?
        public var process: String

        public init(udid: String?, pid: Int, bundleID: String?, process: String) {
            self.udid = udid
            self.pid = pid
            self.bundleID = bundleID
            self.process = process
        }
    }

    /// What happened, one case for each event the probe sends.
    public enum Payload: Sendable, Equatable {
        case status(Status)
        case sessionStarted(session: String, model: String, contextSize: Int?)
        case requestStarted(session: String, request: String)
        case contextExceeded(session: String, tokenCount: Int?, contextSize: Int?)
        case requestCompleted(RequestCompleted)
        case transcriptMeasured(session: String, tokens: Int, entries: Int)
        case setupMeasured(SetupMeasured)
        case sessionEnded(session: String)
    }
}

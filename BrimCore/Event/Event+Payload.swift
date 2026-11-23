extension Event {
    /// What happened: one of the known event types, or a type this build does not know.
    public enum Payload: Sendable, Hashable {
        case sessionStarted(SessionStarted)
        case sessionEnded(SessionEnded)
        case requestStarted(RequestStarted)
        case requestCompleted(RequestCompleted)
        case transcriptMeasured(TranscriptMeasured)
        case setupMeasured(SetupMeasured)
        case contextExceeded(ContextExceeded)
        case probeStatus(ProbeStatus)
        /// A type from a newer producer. Only its name is kept.
        case unknown(type: String)

        /// The event type's wire name.
        public var type: String {
            switch self {
            case .sessionStarted: SessionStarted.type
            case .sessionEnded: SessionEnded.type
            case .requestStarted: RequestStarted.type
            case .requestCompleted: RequestCompleted.type
            case .transcriptMeasured: TranscriptMeasured.type
            case .setupMeasured: SetupMeasured.type
            case .contextExceeded: ContextExceeded.type
            case .probeStatus: ProbeStatus.type
            case let .unknown(type): type
            }
        }

        public var sessionID: SessionID? {
            switch self {
            case let .sessionStarted(payload): payload.session
            case let .sessionEnded(payload): payload.session
            case let .requestStarted(payload): payload.session
            case let .requestCompleted(payload): payload.session
            case let .transcriptMeasured(payload): payload.session
            case let .setupMeasured(payload): payload.session
            case let .contextExceeded(payload): payload.session
            case .probeStatus, .unknown: nil
            }
        }

        public var requestID: RequestID? {
            switch self {
            case let .requestStarted(payload): payload.request
            case let .requestCompleted(payload): payload.request
            default: nil
            }
        }
    }
}

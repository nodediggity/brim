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
        /// Only the name of a type from a newer producer is kept.
        case unknown(type: String)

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
            case .unknown(let type): type
            }
        }

        public var sessionID: SessionID? {
            switch self {
            case .sessionStarted(let payload): payload.session
            case .sessionEnded(let payload): payload.session
            case .requestStarted(let payload): payload.session
            case .requestCompleted(let payload): payload.session
            case .transcriptMeasured(let payload): payload.session
            case .setupMeasured(let payload): payload.session
            case .contextExceeded(let payload): payload.session
            case .probeStatus, .unknown: nil
            }
        }

        public var requestID: RequestID? {
            switch self {
            case .requestStarted(let payload): payload.request
            case .requestCompleted(let payload): payload.request
            default: nil
            }
        }
    }
}

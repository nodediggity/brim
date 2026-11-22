/// The privacy gate (NFR-PRIV-02): every event passes through `storable(_:)` before it is shown, stored or replayed.
public struct StoragePolicy: Sendable, Hashable {
    /// The user opted in to keeping prompt and response text. Off by default.
    public let captureText: Bool

    public init(captureText: Bool = false) {
        self.captureText = captureText
    }

    /// The event to keep, or `nil` to drop it.
    /// Unknown types are dropped: a newer producer might put app text in a type this build can't vet.
    /// Captured text is removed unless `captureText` is on.
    public func storable(_ event: Event) -> Event? {
        switch event.payload {
        case .unknown:
            return nil
        case var .requestCompleted(payload) where payload.text != nil && !captureText:
            payload.text = nil
            var stripped = event
            stripped.payload = .requestCompleted(payload)
            return stripped
        case .sessionStarted, .sessionEnded, .requestStarted, .requestCompleted, .transcriptMeasured, .setupMeasured, .contextExceeded, .probeStatus:
            return event
        }
    }
}

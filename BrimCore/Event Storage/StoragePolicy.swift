/// The privacy gate: every event passes through `storable(_:)` before it is shown, stored or replayed.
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
        if case .unknown = event.payload { return nil }
        var kept = event
        if !captureText {
            kept.text = nil
        }
        return kept
    }
}

import BrimCore

/// What the live model keeps its history in and listens to, besides the demo. By default, nothing.
nonisolated struct LiveDependencies {
    var history: EventHistory?
    var storeFailed: @MainActor (any Error) -> Void = { _ in }
    /// Makes the log source once, after the restore; `nil` when there is none.
    var makeLogSource: (@MainActor () -> any HostContextSizeReceiving)?
    var readHostContextSize: @Sendable () async -> Int? = { nil }
    /// Every simulator, from the monitor the log source also polls with; `nil` when nothing is watched.
    var simulatorUpdates: (@MainActor () -> AsyncStream<SimulatorMonitor.Update>)?
}

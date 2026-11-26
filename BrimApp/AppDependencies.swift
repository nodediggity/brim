import BrimCore

/// What Brim keeps its history in and listens to. By default, nothing.
nonisolated struct AppDependencies {
    var history: EventHistory?
    var sessionNames: (any SessionNamesStore)?
    var storagePolicy = StoragePolicy()
    var budget = ContextBudget.default
    var storeFailed: @MainActor (any Error) -> Void = { _ in }
    /// Makes the log source once, after the restore; `nil` when there is none.
    var makeLogSource: (@MainActor () -> any HostContextSizeReceiving)?
    var readHostContextSize: @Sendable () async -> Int? = { nil }
    /// The booted simulators, from the monitor the log source also polls with; `nil` when nothing is watched.
    var simulatorUpdates: (@MainActor () -> AsyncStream<SimulatorMonitor.Update>)?
    /// The Mac's model, read at each presentation of the popover; a usable macOS 27.0 model unless given.
    var hostModel: @MainActor () -> HostModel = { HostModel(majorVersion: 27, minorVersion: 0, availability: .available) }
    var openSettings: @MainActor () -> Void = {}
    var openSimulator: @MainActor () -> Void = {}
}

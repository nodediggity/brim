import BrimCore
import Foundation

/// What Brim keeps its history in and listens to. By default, nothing.
nonisolated struct AppDependencies {
    var history: any EventArchive = NullEventArchive()
    var sessionNames: any SessionNamesStore = NullSessionNamesStore()
    var settings: any SettingsStore = NullSettingsStore()
    var storeFailed: @MainActor (any Error) -> Void = { _ in }
    /// Makes the sources once, after the restore.
    var makeSources: @MainActor () -> [any EventSource] = { [] }
    /// The booted simulators, from the monitor the log source also polls with; `nil` when nothing is watched.
    var simulatorUpdates: (@MainActor () -> AsyncStream<[SimulatorDevice]>)?
    /// Read at each presentation of the popover.
    var hostModel: @MainActor () -> HostModel = { HostModel(majorVersion: 27, minorVersion: 0, availability: .available) }
    /// The folder the history is stored in, shown in Settings.
    var storeDirectory: URL = .applicationSupportDirectory.appending(path: "Brim/events", directoryHint: .isDirectory)
    var checkPredicate: @MainActor (String) async throws(CancellationError) -> LogPredicateChecker.Outcome = { _ in .accepted }
    var revealInFinder: @MainActor (URL) -> Void = { _ in }
    var openAppleIntelligenceSettings: @MainActor () -> Void = {}
    var openSimulator: @MainActor () -> Void = {}
}

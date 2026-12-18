import AppKit
import BrimCore

/// What Brim keeps its history in and listens to. By default, nothing.
nonisolated struct AppDependencies {
    var history: any EventArchive = NullEventArchive()
    var sessionNames: any SessionNamesStore = NullSessionNamesStore()
    var settings: any SettingsStore = NullSettingsStore()
    var inspectorView: any InspectorViewStore = NullInspectorViewStore()
    var storeFailed: @MainActor (any Error) -> Void = { _ in }
    /// Makes the sources once, after the restore.
    var makeSources: @MainActor () -> [any EventSource] = { [] }
    var stopSourcesNow: @MainActor () -> Void = {}
    /// The booted simulators, from the monitor the log source also polls with; `nil` when nothing is watched.
    var simulatorUpdates: (@MainActor () -> AsyncStream<[SimulatorDevice]>)?
    /// Read at each presentation of the popover.
    var hostModel: @MainActor () -> HostModel = { HostModel(majorVersion: 27, minorVersion: 0, availability: .available) }
    /// The folder the history is stored in, shown in Settings.
    var storeDirectory: URL = AppComposer.eventStoreURL(environment: [:]).deletingLastPathComponent()
    var checkPredicate: @MainActor (String) async throws(CancellationError) -> LogPredicateChecker.Outcome = { _ in .accepted }
    var revealInFinder: @MainActor (URL) -> Void = { _ in }
    var openAppleIntelligenceSettings: @MainActor () -> Void = {}
    var openSimulator: @MainActor () -> Void = {}
    /// The save panel, alert and Finder for an export, the panel a sheet on the window when there is one.
    var exportView: @MainActor (NSWindow?) -> any ExportView = { _ in NullExportView() }
    var exportFiles: any ExportFileWriter = AtomicFileWriter()
    var relaunching: ProbeRelaunchConfiguration = .unavailable
    var notifications: any NotificationDelivery = NullNotificationDelivery()
    var notificationDropped: @MainActor (AlertNotification, AlertNotifier.Drop) -> Void = { _, _ in }
    /// Calls `action` every `interval` seconds for the rest of the run.
    var repeating: @MainActor (_ interval: TimeInterval, _ action: @escaping @MainActor () -> Void) -> Void = { _, _ in }
    /// Puts a window on screen in front.
    var orderFront: @MainActor (NSWindow) -> Void = { _ in }
    /// Hands on the session of each notification clicked.
    var listenForNotificationClicks: @MainActor (@escaping @MainActor (Session.Key) -> Void) -> Void = { _ in }
}

extension AppDependencies {
    /// Brim has no Dock icon, so it's activated first to bring the window in front of the app in use.
    @MainActor static func orderFrontActive(_ window: NSWindow) {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

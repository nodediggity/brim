import BrimCore
import Foundation

/// Without a store, Brim runs on and keeps nothing.
final class NullEventArchive: EventArchive {
    let storagePolicy = StoragePolicy()

    func save(_ event: Event) {}
    func setCaptureText(_ captureText: Bool) -> Int { 0 }
    func stored(since timestamp: Double) -> [Event] { [] }
    func restore() -> StoredEvents { StoredEvents(events: []) }
    func setRetention(_ retention: Retention) {}
    func applyRetention() {}
    func deleteAll() {}
}

@MainActor
final class NullSessionNamesStore: SessionNamesStore {
    nonisolated init() {}

    func load() -> SessionNames { SessionNames() }
    func save(_ names: SessionNames) {}
}

@MainActor
final class NullSettingsStore: SettingsStore {
    nonisolated init() {}

    func load() -> Settings { Settings() }
    func save(_ settings: Settings) {}
}

/// Without the system's notification centre, every notification is refused.
@MainActor
final class NullNotificationDelivery: NotificationDelivery {
    nonisolated init() {}

    func currentAuthorization() async -> NotificationAuthorization { .denied }
    func requestAuthorization() async -> Bool { false }
    func deliver(_ notification: AlertNotification) async throws {}
}

@MainActor
final class NullInspectorViewStore: InspectorViewStore {
    nonisolated init() {}

    func load() -> InspectorView { .tokens }
    func save(_ view: InspectorView) {}
}

/// Without a save panel, every export is cancelled.
@MainActor
final class NullExportView: ExportView {
    func chooseDestination(_ panel: ExportPanelViewModel) async -> ExportDestination? { nil }
    func showFailure(_ alert: ExportAlertViewModel) {}
    func reveal(_ urls: [URL]) {}
}

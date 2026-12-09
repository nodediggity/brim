import BrimCore

/// Without a store, Brim runs on and keeps nothing.
final class NullEventArchive: EventArchive {
    let storagePolicy = StoragePolicy()
    let retention = Retention()

    func save(_ event: Event) {}
    func setCaptureText(_ captureText: Bool) -> Int { 0 }
    func restore() -> StoredEvents { StoredEvents(events: []) }
    func applyRetention() {}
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

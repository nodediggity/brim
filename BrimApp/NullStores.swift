import BrimCore

/// Without a store, Brim runs on and keeps nothing.
final class NullEventArchive: EventArchive {
    let storagePolicy = StoragePolicy()

    func save(_ event: Event) {}
    func setCaptureText(_ captureText: Bool) -> Int { 0 }
    func restore(retentionDays: Int) -> StoredEvents { StoredEvents(events: []) }
    func applyRetention(days: Int) {}
}

@MainActor
final class NullSessionNamesStore: SessionNamesStore {
    nonisolated init() {}

    func load() -> SessionNames { SessionNames() }
    func save(_ names: SessionNames) {}
}

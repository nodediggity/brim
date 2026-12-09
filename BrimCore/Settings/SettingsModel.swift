/// Holds the user's settings, saving each change and telling of it.
@MainActor
public final class SettingsModel {
    public private(set) var settings: Settings
    private let store: any SettingsStore
    private let changed: @MainActor () -> Void

    public init(store: any SettingsStore, changed: @escaping @MainActor () -> Void) {
        self.store = store
        self.changed = changed
        settings = store.load()
    }

    /// A change that leaves the settings as they were is neither saved nor told.
    public func update(_ change: (inout Settings) -> Void) {
        var updated = settings
        change(&updated)
        guard updated != settings else { return }
        settings = updated
        store.save(updated)
        changed()
    }
}

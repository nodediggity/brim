/// Loads, gives and saves the names the user gives sessions.
@MainActor
public final class SessionNaming {
    private let store: any SessionNamesStore
    private var names = SessionNames()
    private var loaded = false

    public init(store: any SessionNamesStore) {
        self.store = store
    }

    public func load(since cutoff: Double) {
        guard !loaded else { return }
        loaded = true
        names = store.load()
        names.prune(before: cutoff)
    }

    public func name(for key: Session.Key, foldedKeys: [Session.Key] = []) -> String? {
        names.name(for: key, foldedKeys: foldedKeys)
    }

    public func rename(_ key: Session.Key, foldedKeys: [Session.Key] = [], to name: String, at now: Double) {
        for folded in foldedKeys {
            names.setName("", for: folded, at: now)
        }
        names.setName(name, for: key, at: now)
        store.save(names)
    }
}

@MainActor
public final class SessionNaming {
    private let store: (any SessionNamesStore)?
    private var names = SessionNames()
    private var loaded = false

    public init(store: (any SessionNamesStore)?) {
        self.store = store
    }

    public func load(since cutoff: Double) {
        guard !loaded else { return }
        loaded = true
        guard let store else { return }
        names = store.load()
        names.prune(before: cutoff)
    }

    public func name(for key: Session.Key, mergedKeys: [Session.Key] = []) -> String? {
        names.name(for: key, mergedKeys: mergedKeys)
    }

    public func rename(_ key: Session.Key, mergedKeys: [Session.Key] = [], to name: String, at now: Double) {
        for merged in mergedKeys {
            names.setName("", for: merged, at: now)
        }
        names.setName(name, for: key, at: now)
        store?.save(names)
    }
}

/// The names the user gives sessions, kept in the store when there is one.
@MainActor
public final class SessionNaming {
    private let store: (any SessionNamesStore)?
    private var names = SessionNames()
    private var loaded = false

    /// - Parameter store: keeps the names between launches; without one, they last until the app quits.
    public init(store: (any SessionNamesStore)?) {
        self.store = store
    }

    /// Loads the names saved at or after `cutoff`. Only the first call does anything.
    public func load(since cutoff: Double) {
        guard !loaded else { return }
        loaded = true
        guard let store else { return }
        names = store.load()
        names.prune(before: cutoff)
    }

    /// The session's name, else one given to a copy folded into it.
    public func name(for key: Session.Key, mergedKeys: [Session.Key] = []) -> String? {
        names.name(for: key, mergedKeys: mergedKeys)
    }

    /// Names the session, replacing any name given to a copy folded into it; a blank name clears it. Saves the names.
    public func rename(_ key: Session.Key, mergedKeys: [Session.Key] = [], to name: String, at now: Double) {
        for merged in mergedKeys {
            names.setName("", for: merged, at: now)
        }
        names.setName(name, for: key, at: now)
        store?.save(names)
    }
}

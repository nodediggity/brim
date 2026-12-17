import Foundation

/// Keeps the session names as JSON in the user's defaults.
@MainActor
public final class UserDefaultsSessionNamesStore: SessionNamesStore {
    private let defaults: UserDefaults
    private static let key = "sessionNames"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> SessionNames {
        guard let data = defaults.data(forKey: Self.key),
            let stored = try? JSONDecoder().decode([StoredName].self, from: data)
        else { return SessionNames() }
        var names = SessionNames()
        for name in stored {
            names.setName(name.name, for: name.key, at: name.savedAt)
        }
        return names
    }

    public func save(_ names: SessionNames) {
        let stored = names.entries.map { key, entry in StoredName(key: key, entry: entry) }
        guard let data = try? JSONEncoder().encode(stored) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// One name as saved, kept apart from the model so the saved format changes only on purpose.
    private struct StoredName: Codable {
        var udid: String?
        var pid: Int
        var session: String
        var name: String
        var savedAt: Double

        init(key: Session.Key, entry: SessionNames.Entry) {
            udid = key.processID.udid
            pid = key.processID.pid
            session = key.session.rawValue
            name = entry.name
            savedAt = entry.savedAt
        }

        var key: Session.Key {
            Session.Key(udid: udid, pid: pid, session: SessionID(rawValue: session))
        }
    }
}

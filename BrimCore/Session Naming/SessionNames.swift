import Foundation

/// The names the user gave sessions, each with when it was saved, so names can be pruned with the event history.
public struct SessionNames: Sendable, Equatable {
    public struct Entry: Sendable, Hashable {
        public var name: String
        /// When it was named, for pruning.
        public var savedAt: Double

        public init(name: String, savedAt: Double) {
            self.name = name
            self.savedAt = savedAt
        }
    }

    public private(set) var entries: [Session.Key: Entry] = [:]

    public init() {}

    /// The longest name kept, in characters.
    public static let maxLength = 60

    /// The name under `key`, else the first under `mergedKeys`, the keys of the sessions folded into it, by their text.
    public func name(for key: Session.Key, mergedKeys: [Session.Key] = []) -> String? {
        ([key] + mergedKeys.sorted()).lazy.compactMap { entries[$0]?.name }.first
    }

    /// Keeps the name trimmed of whitespace and newlines and cut to `maxLength`; a blank name removes it.
    public mutating func setName(_ name: String, for key: Session.Key, at now: Double) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        entries[key] = name.isEmpty ? nil : Entry(name: name, savedAt: now)
    }

    /// Drops the names saved before `cutoff`, as the history they describe is.
    public mutating func prune(before cutoff: Double) {
        entries = entries.filter { $0.value.savedAt >= cutoff }
    }
}

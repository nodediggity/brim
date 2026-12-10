import Foundation
import Synchronization

/// Decides what of the live events is kept between launches, and what is given back.
public actor EventHistory {
    private let store: EventStore
    private let policy: Mutex<StoragePolicy>
    private let now: @Sendable () -> Date
    private var retention: Retention

    public init(
        store: EventStore, policy: StoragePolicy = StoragePolicy(), retention: Retention = Retention(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.store = store
        self.policy = Mutex(policy)
        self.retention = retention
        self.now = now
    }

    public nonisolated var storagePolicy: StoragePolicy {
        policy.withLock { $0 }
    }

    /// For later retention and restores.
    public func setRetention(_ retention: Retention) {
        self.retention = retention
    }

    public func deleteAll() throws {
        try store.deleteAll()
    }

    public func save(_ event: Event) throws {
        guard let storable = storagePolicy.storable(event) else { return }
        try store.insert([storable])
    }

    /// Switches the policy for later saves and restores. Turning capture off also removes the stored text,
    /// after any save already made and before any later one, and returns how many events had text.
    @discardableResult
    public func setCaptureText(_ captureText: Bool) throws -> Int {
        policy.withLock { $0 = StoragePolicy(captureText: captureText) }
        return captureText ? 0 : try store.removeCapturedText()
    }

    /// Deletes the events older than the retention's days, by exact age; less than a day counts as one.
    public func applyRetention() throws {
        try store.deleteEvents(before: Retention.cutoff(days: retention.days, before: now()))
    }

    /// The stored events since `timestamp` as the policy allows them now, without applying retention.
    public func stored(since timestamp: Double) throws -> [Event] {
        let policy = storagePolicy
        return try store.retrieve(since: timestamp).events.compactMap(policy.storable)
    }

    /// Applies retention, removes stored text while capture is off (in case an earlier removal failed), then gives back
    /// the events of the retention's restored days as the policy allows them now. Events it drops count as unreadable.
    public func restore() throws -> StoredEvents {
        try applyRetention()
        let policy = storagePolicy
        if !policy.captureText {
            _ = try store.removeCapturedText()
        }
        let stored = try store.retrieve(since: Retention.cutoff(days: retention.restoredDays, before: now()))
        let events = stored.events.compactMap(policy.storable)
        return StoredEvents(events: events, unreadable: stored.unreadable + stored.events.count - events.count)
    }
}

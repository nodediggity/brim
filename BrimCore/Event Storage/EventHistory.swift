import Foundation

/// Decides what of the live events is kept between launches, and what is given back.
public actor EventHistory {
    private let store: EventStore
    private let now: @Sendable () -> Date
    private var retention: Retention

    public init(
        store: EventStore, retention: Retention = Retention(), now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.store = store
        self.retention = retention
        self.now = now
    }

    /// For later retention and restores.
    public func setRetention(_ retention: Retention) {
        self.retention = retention
    }

    public func deleteAll() throws {
        try store.deleteAll()
    }

    /// Saves the event as given: the policy has already been applied to it.
    public func save(_ event: Event) throws {
        try store.insert([event])
    }

    /// Returns how many events had text.
    @discardableResult
    public func removeCapturedText() throws -> Int {
        try store.removeCapturedText()
    }

    /// Deletes the events older than the retention's days, by exact age; less than a day counts as one.
    public func applyRetention() throws {
        try store.deleteEvents(before: Retention.cutoff(days: retention.days, before: now()))
    }

    /// The stored events since `timestamp`, without applying retention.
    public func stored(since timestamp: Double) throws -> [Event] {
        try store.retrieve(since: timestamp).events
    }

    /// Applies retention, removes stored text while capture is off (in case an earlier removal failed), then gives back
    /// the events of the retention's restored days as the policy allows them. Events it drops count as unreadable.
    public func restore(captureText: Bool) throws -> StoredEvents {
        try applyRetention()
        let policy = StoragePolicy(captureText: captureText)
        if !captureText {
            _ = try store.removeCapturedText()
        }
        let stored = try store.retrieve(since: Retention.cutoff(days: Retention.restoredDays, before: now()))
        let events = stored.events.compactMap(policy.storable)
        return StoredEvents(events: events, unreadable: stored.unreadable + stored.events.count - events.count)
    }
}

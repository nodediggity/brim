import Foundation

/// Decides what of the live events is kept between launches, and what is given back.
public actor EventHistory {
    private let store: EventStore
    private var policy: StoragePolicy
    private let now: @Sendable () -> Date

    public init(store: EventStore, policy: StoragePolicy = StoragePolicy(), now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.policy = policy
        self.now = now
    }

    /// Stores the event as the policy allows it. Demo events are never stored.
    public func save(_ event: Event) throws {
        guard event.source != .demo, let storable = policy.storable(event) else { return }
        try store.insert([storable])
    }

    /// Switches the policy for later saves and restores. Turning capture off also removes the stored text,
    /// after any save already made and before any later one, and returns how many events had text.
    @discardableResult
    public func setCaptureText(_ captureText: Bool) throws -> Int {
        policy = StoragePolicy(captureText: captureText)
        return captureText ? 0 : try store.removeCapturedText()
    }

    /// Deletes the events older than `days`, by exact age; less than a day counts as one.
    public func applyRetention(days: Int) throws {
        try store.deleteEvents(before: timestamp(daysAgo: max(days, 1)))
    }

    /// Applies retention, removes stored text while capture is off (in case an earlier removal failed),
    /// then gives back the last day's events as the policy allows them now. Events the policy drops count as unreadable.
    public func restore(retentionDays: Int) throws -> StoredEvents {
        try applyRetention(days: retentionDays)
        if !policy.captureText {
            _ = try store.removeCapturedText()
        }
        let stored = try store.retrieve(since: timestamp(daysAgo: 1))
        let events = stored.events.compactMap(policy.storable)
        return StoredEvents(events: events, unreadable: stored.unreadable + stored.events.count - events.count)
    }

    /// `days` before now, in milliseconds since the Unix epoch, as event timestamps are.
    private func timestamp(daysAgo days: Int) -> Double {
        (now().timeIntervalSince1970 - Double(days) * 86_400) * 1_000
    }
}

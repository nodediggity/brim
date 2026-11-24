/// Decides what of the live events is kept between launches, and what is given back.
public actor EventHistory {
    private let store: EventStore
    private var policy: StoragePolicy

    public init(store: EventStore, policy: StoragePolicy = StoragePolicy()) {
        self.store = store
        self.policy = policy
    }

    /// Stores the event as the policy allows it. Demo events are never stored.
    public func save(_ event: Event) throws {
        guard event.source != .demo, let storable = policy.storable(event) else { return }
        try store.insert([storable])
    }
}

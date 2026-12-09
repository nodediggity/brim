/// Where events from live sources are kept between launches.
public protocol EventStore: Sendable {
    /// Keeps the events after those already stored, in the order given.
    func insert(_ events: [Event]) throws

    /// The stored events with a timestamp at or after `timestamp`, in the order they were inserted.
    func retrieve(since timestamp: Double) throws -> StoredEvents

    /// Deletes the stored events with a timestamp before `timestamp`.
    func deleteEvents(before timestamp: Double) throws

    /// Deletes every stored event. The store stays usable.
    func deleteAll() throws

    /// Removes the captured text of every stored event, so none is left behind, and returns how many events had text.
    func removeCapturedText() throws -> Int
}

/// What a store gave back, and how many records it couldn't read.
public struct StoredEvents: Sendable, Hashable {
    public var events: [Event]
    /// Records in the range that could not be read back as events.
    public var unreadable: Int

    public init(events: [Event], unreadable: Int = 0) {
        self.events = events
        self.unreadable = unreadable
    }
}

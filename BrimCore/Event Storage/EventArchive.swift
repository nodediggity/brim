public protocol EventArchive: AnyObject, Sendable {
    func save(_ event: Event) async throws
    func restore(retentionDays: Int) async throws -> StoredEvents
    func applyRetention(days: Int) async throws
}

extension EventHistory: EventArchive {}

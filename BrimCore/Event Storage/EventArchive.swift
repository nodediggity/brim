public protocol EventArchive: AnyObject, Sendable {
    /// Read as each event arrives, so what is shown and what is stored follow one policy.
    var storagePolicy: StoragePolicy { get }
    func save(_ event: Event) async throws
    @discardableResult
    func setCaptureText(_ captureText: Bool) async throws -> Int
    func restore(retentionDays: Int) async throws -> StoredEvents
    func applyRetention(days: Int) async throws
}

extension EventHistory: EventArchive {}

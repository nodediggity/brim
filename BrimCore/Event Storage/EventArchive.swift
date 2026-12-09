/// The history as the app sees it: saving, restoring, retention and the storage policy.
public protocol EventArchive: AnyObject, Sendable {
    /// Read as each event arrives, so what is shown and what is stored follow one policy.
    var storagePolicy: StoragePolicy { get }
    var retention: Retention { get }
    func save(_ event: Event) async throws
    @discardableResult
    func setCaptureText(_ captureText: Bool) async throws -> Int
    func restore() async throws -> StoredEvents
    func applyRetention() async throws
}

extension EventHistory: EventArchive {}

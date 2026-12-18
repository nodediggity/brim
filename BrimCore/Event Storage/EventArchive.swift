/// The history as the app sees it: saving, restoring, reading for an export, retention and removing captured text.
public protocol EventArchive: StoredEventReader, AnyObject {
    func save(_ event: Event) async throws
    @discardableResult
    func removeCapturedText() async throws -> Int
    func restore(captureText: Bool) async throws -> StoredEvents
    func setRetention(_ retention: Retention) async
    func applyRetention() async throws
    func deleteAll() async throws
}

extension EventHistory: EventArchive {}

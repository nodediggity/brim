import BrimCore
import Synchronization
import XCTest

/// Keeps nothing. Gives back `stored` to an export and `restored` to the launch, holding the restore open until
/// `finishRestoring()` when asked, fulfilling `restoring` once it holds, and counts deletions.
final class EventArchiveStub: EventArchive {
    let storagePolicy = StoragePolicy()
    let restoring = XCTestExpectation(description: "Wait for the restore to be held")
    private let stored: [Event]
    private let restored: [Event]
    private let holdsRestore: Bool
    private let restore = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let deleted = Mutex(0)

    init(stored: [Event] = [], restored: [Event] = [], holdsRestore: Bool = false) {
        self.stored = stored
        self.restored = restored
        self.holdsRestore = holdsRestore
    }

    var deletions: Int { deleted.withLock { $0 } }

    func finishRestoring() {
        restore.withLock { $0 }?.resume()
    }

    func save(_ event: Event) {}
    func setCaptureText(_ captureText: Bool) -> Int { 0 }
    func stored(since timestamp: Double) -> [Event] { stored }
    func setRetention(_ retention: Retention) {}
    func applyRetention() {}
    func deleteAll() { deleted.withLock { $0 += 1 } }

    func restore() async -> StoredEvents {
        if holdsRestore {
            await withCheckedContinuation { continuation in
                restore.withLock { $0 = continuation }
                restoring.fulfill()
            }
        }
        return StoredEvents(events: restored)
    }
}

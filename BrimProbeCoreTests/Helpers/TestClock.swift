import Foundation
import Synchronization

/// A clock that moves only when the test moves it.
final class TestClock: Sendable {
    private let elapsed = Mutex<TimeInterval>(0)

    func advance(by seconds: TimeInterval) {
        elapsed.withLock { $0 += seconds }
    }

    func now(from start: Date) -> Date {
        start + elapsed.withLock { $0 }
    }
}

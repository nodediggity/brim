import BrimCore
import XCTest

extension XCTestCase {
    /// An event history on a store spy, its clock stopped at `now`, both tracked for leaks.
    @MainActor
    func makeEventHistory(
        policy: StoragePolicy = StoragePolicy(), retention: Retention = Retention(), now: Date = Date(timeIntervalSince1970: 1_760_178_000),
        file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: EventHistory, store: EventStoreSpy) {
        let store = EventStoreSpy()
        let sut = EventHistory(store: store, policy: policy, retention: retention, now: { now })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, store)
    }
}

/// A completed request carrying captured text.
func requestWithText() -> Event {
    makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90), text: .init(prompt: "Hi")))
}

/// `requestWithText()` without its text.
func requestWithoutText() -> Event {
    makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90)))
}

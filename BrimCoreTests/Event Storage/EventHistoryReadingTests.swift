import BrimCore
import XCTest

@MainActor
final class EventHistoryReadingTests: XCTestCase {
    func test_stored_retrievesSinceTheTimeWithoutApplyingRetention() async throws {
        let (sut, store) = makeEventHistory()

        _ = try await sut.stored(since: 1_000)

        XCTAssertEqual(store.messages, [.retrieve(since: 1_000)])
    }

    func test_stored_deliversTheStoredEventsThroughThePolicy() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: false))
        let plain = makeEvent(makeSessionStarted("4242-1"))
        store.stub {
            $0.retrieval = .success(StoredEvents(events: [plain, makeEvent(.unknown(type: "session.paused")), requestWithText()], unreadable: 3))
        }

        let stored = try await sut.stored(since: 1_000)

        XCTAssertEqual(stored, [plain, requestWithoutText()])
    }

    func test_stored_deliversTheRetrievalError() async {
        let (sut, store) = makeEventHistory()
        store.stub { $0.retrieval = .failure(anyError()) }

        await assertThrowsAnyError { _ = try await sut.stored(since: 1_000) }
    }
}

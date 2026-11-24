import XCTest
import BrimCore

final class EventHistoryRestoreTests: XCTestCase {
    func test_applyRetention_deletesEventsOlderThanTheRetentionPeriod() async throws {
        let now = Date(timeIntervalSince1970: 1_760_178_000)
        let (sut, store) = makeSUT(now: now)

        try await sut.applyRetention(days: 7)

        XCTAssertEqual(store.messages, [.deleteEvents(before: milliseconds(now, minusDays: 7))])
    }

    func test_applyRetention_countsLessThanOneDayAsOne() async throws {
        let now = Date(timeIntervalSince1970: 1_760_178_000)
        let (sut, store) = makeSUT(now: now)

        try await sut.applyRetention(days: 0)
        try await sut.applyRetention(days: -3)

        XCTAssertEqual(store.messages, [.deleteEvents(before: milliseconds(now, minusDays: 1)), .deleteEvents(before: milliseconds(now, minusDays: 1))])
    }

    func test_applyRetention_deliversTheStoresError() async {
        let (sut, store) = makeSUT()
        store.stub { $0.deletionError = anyError() }

        await assertThrowsAnyError { try await sut.applyRetention(days: 7) }
    }

    func test_restore_appliesRetentionThenRetrievesTheLast24Hours() async throws {
        let now = Date(timeIntervalSince1970: 1_760_178_000)
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: true), now: now)

        _ = try await sut.restore(retentionDays: 7)

        XCTAssertEqual(store.messages, [.deleteEvents(before: milliseconds(now, minusDays: 7)), .retrieve(since: milliseconds(now, minusDays: 1))])
    }

    func test_restore_removesStoredTextBeforeRetrievingWhenCaptureIsOff() async throws {
        let now = Date(timeIntervalSince1970: 1_760_178_000)
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: false), now: now)

        _ = try await sut.restore(retentionDays: 7)

        XCTAssertEqual(store.messages, [.deleteEvents(before: milliseconds(now, minusDays: 7)), .removeCapturedText, .retrieve(since: milliseconds(now, minusDays: 1))])
    }

    func test_restore_deliversTheRemovalErrorWithoutRetrieving() async {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: false))
        store.stub { $0.removal = .failure(anyError()) }

        await assertThrowsAnyError { _ = try await sut.restore(retentionDays: 7) }
        XCTAssertFalse(store.messages.contains { if case .retrieve = $0 { true } else { false } })
    }

    func test_restore_deliversStoredEventsThroughThePolicyCountingWhatItDropsAsUnreadable() async throws {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: false))
        let plain = makeEvent(makeSessionStarted("4242-1"))
        let withText = makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90), text: .init(prompt: "Hi")))
        store.stub { $0.retrieval = .success(StoredEvents(events: [plain, makeEvent(.unknown(type: "session.paused")), withText], unreadable: 3)) }

        let restored = try await sut.restore(retentionDays: 7)

        XCTAssertEqual(restored, StoredEvents(events: [plain, makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90)))], unreadable: 4))
    }

    func test_restore_keepsCapturedTextWhenCaptureIsOn() async throws {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: true))
        let withText = makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90), text: .init(prompt: "Hi")))
        store.stub { $0.retrieval = .success(StoredEvents(events: [withText])) }

        let restored = try await sut.restore(retentionDays: 7)

        XCTAssertEqual(restored, StoredEvents(events: [withText]))
    }

    func test_restore_deliversTheRetentionErrorWithoutRetrieving() async {
        let (sut, store) = makeSUT()
        store.stub { $0.deletionError = anyError() }

        await assertThrowsAnyError { _ = try await sut.restore(retentionDays: 7) }
        XCTAssertFalse(store.messages.contains { if case .retrieve = $0 { true } else { false } })
    }

    func test_restore_deliversTheRetrievalError() async {
        let (sut, store) = makeSUT()
        store.stub { $0.retrieval = .failure(anyError()) }

        await assertThrowsAnyError { _ = try await sut.restore(retentionDays: 7) }
    }

    // MARK: - Helpers

    private func makeSUT(policy: StoragePolicy = StoragePolicy(), now: Date = Date(timeIntervalSince1970: 1_760_178_000), file: StaticString = #filePath, line: UInt = #line) -> (sut: EventHistory, store: EventStoreSpy) {
        let store = EventStoreSpy()
        let sut = EventHistory(store: store, policy: policy, now: { now })
        addTeardownBlock { [weak sut, weak store] in
            XCTAssertNil(sut, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
            XCTAssertNil(store, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
        }
        return (sut, store)
    }

    /// `days` before `date`, in milliseconds since the Unix epoch, as event timestamps are.
    private func milliseconds(_ date: Date, minusDays days: Int) -> Double {
        (date.timeIntervalSince1970 - Double(days) * 86_400) * 1_000
    }
}

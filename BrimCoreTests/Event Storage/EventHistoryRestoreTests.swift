import XCTest
import BrimCore

@MainActor
final class EventHistoryRestoreTests: XCTestCase {
    func test_applyRetention_deletesEventsOlderThanTheRetentionPeriod() async throws {
        let (sut, store) = makeEventHistory()

        try await sut.applyRetention(days: 7)

        XCTAssertEqual(store.messages, [.deleteEvents(before: sevenDaysAgo)])
    }

    func test_applyRetention_countsLessThanOneDayAsOne() async throws {
        let (sut, store) = makeEventHistory()

        try await sut.applyRetention(days: 0)
        try await sut.applyRetention(days: -3)

        XCTAssertEqual(store.messages, [.deleteEvents(before: oneDayAgo), .deleteEvents(before: oneDayAgo)])
    }

    func test_applyRetention_deliversTheStoresError() async {
        let (sut, store) = makeEventHistory()
        store.stub { $0.deletion = .failure(anyError()) }

        await assertThrowsAnyError { try await sut.applyRetention(days: 7) }
    }

    func test_restore_appliesRetentionThenRetrievesTheLast24Hours() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: true))

        _ = try await sut.restore(retentionDays: 7)

        XCTAssertEqual(store.messages, [.deleteEvents(before: sevenDaysAgo), .retrieve(since: oneDayAgo)])
    }

    func test_restore_removesStoredTextBeforeRetrievingWhenCaptureIsOff() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: false))

        _ = try await sut.restore(retentionDays: 7)

        XCTAssertEqual(store.messages, [.deleteEvents(before: sevenDaysAgo), .removeCapturedText, .retrieve(since: oneDayAgo)])
    }

    func test_restore_deliversTheRemovalErrorWithoutRetrieving() async {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: false))
        store.stub { $0.removal = .failure(anyError()) }

        await assertThrowsAnyError { _ = try await sut.restore(retentionDays: 7) }
        XCTAssertFalse(store.messages.contains { if case .retrieve = $0 { true } else { false } })
    }

    func test_restore_deliversStoredEventsThroughThePolicyCountingWhatItDropsAsUnreadable() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: false))
        let plain = makeEvent(makeSessionStarted("4242-1"))
        let withText = requestWithText()
        store.stub { $0.retrieval = .success(StoredEvents(events: [plain, makeEvent(.unknown(type: "session.paused")), withText], unreadable: 3)) }

        let restored = try await sut.restore(retentionDays: 7)

        XCTAssertEqual(restored, StoredEvents(events: [plain, requestWithoutText()], unreadable: 4))
    }

    func test_restore_keepsCapturedTextWhenCaptureIsOn() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: true))
        let withText = requestWithText()
        store.stub { $0.retrieval = .success(StoredEvents(events: [withText])) }

        let restored = try await sut.restore(retentionDays: 7)

        XCTAssertEqual(restored, StoredEvents(events: [withText]))
    }

    func test_restore_deliversTheRetentionErrorWithoutRetrieving() async {
        let (sut, store) = makeEventHistory()
        store.stub { $0.deletion = .failure(anyError()) }

        await assertThrowsAnyError { _ = try await sut.restore(retentionDays: 7) }
        XCTAssertFalse(store.messages.contains { if case .retrieve = $0 { true } else { false } })
    }

    func test_restore_deliversTheRetrievalError() async {
        let (sut, store) = makeEventHistory()
        store.stub { $0.retrieval = .failure(anyError()) }

        await assertThrowsAnyError { _ = try await sut.restore(retentionDays: 7) }
    }

    // MARK: - Helpers

    /// Seven days and one day before `makeEventHistory`'s clock (1_760_178_000 s), in milliseconds.
    private let sevenDaysAgo: Double = 1_759_573_200_000
    private let oneDayAgo: Double = 1_760_091_600_000
}

import XCTest
import BrimCore

final class EventHistoryCaptureTests: XCTestCase {
    func test_setCaptureTextOff_removesStoredTextAfterEarlierSavesAndLeavesItOutOfLaterOnes() async throws {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: true))
        let withText = makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90), text: .init(prompt: "Hi")))
        let withoutText = makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90)))

        try await sut.save(withText)
        try await sut.setCaptureText(false)
        try await sut.save(withText)

        XCTAssertEqual(store.messages, [.insert([withText]), .removeCapturedText, .insert([withoutText])])
    }

    func test_setCaptureTextOff_deliversHowManyEventsHadText() async throws {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: true))
        store.stub { $0.removal = .success(3) }

        let removed = try await sut.setCaptureText(false)

        XCTAssertEqual(removed, 3)
    }

    func test_setCaptureTextOff_deliversTheStoresErrorAndStillLeavesTextOutOfLaterSaves() async throws {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: true))
        store.stub { $0.removal = .failure(anyError()) }

        await assertThrowsAnyError { try await sut.setCaptureText(false) }
        try await sut.save(makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90), text: .init(prompt: "Hi"))))

        XCTAssertEqual(store.messages, [.removeCapturedText, .insert([makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90)))])])
    }

    func test_setCaptureTextOn_removesNothingAndKeepsTextFromLaterSaves() async throws {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: false))
        let withText = makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90), text: .init(prompt: "Hi")))

        let removed = try await sut.setCaptureText(true)
        try await sut.save(withText)

        XCTAssertEqual(removed, 0)
        XCTAssertEqual(store.messages, [.insert([withText])])
    }

    // MARK: - Helpers

    private func makeSUT(policy: StoragePolicy, file: StaticString = #filePath, line: UInt = #line) -> (sut: EventHistory, store: EventStoreSpy) {
        let store = EventStoreSpy()
        let sut = EventHistory(store: store, policy: policy)
        addTeardownBlock { [weak sut, weak store] in
            XCTAssertNil(sut, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
            XCTAssertNil(store, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
        }
        return (sut, store)
    }
}

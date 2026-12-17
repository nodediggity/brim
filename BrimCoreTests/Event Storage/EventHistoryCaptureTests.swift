import BrimCore
import XCTest

@MainActor
final class EventHistoryCaptureTests: XCTestCase {
    func test_storagePolicy_isTheOneGivenUntilCaptureIsSwitched() async throws {
        let (sut, _) = makeEventHistory(policy: StoragePolicy(captureText: true))
        XCTAssertEqual(sut.storagePolicy, StoragePolicy(captureText: true))

        try await sut.setCaptureText(false)

        XCTAssertEqual(sut.storagePolicy, StoragePolicy(captureText: false))
    }

    func test_setCaptureTextOff_removesStoredTextAfterEarlierSavesAndLeavesItOutOfLaterOnes() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: true))
        let withText = requestWithText()
        let withoutText = requestWithoutText()

        try await sut.save(withText)
        try await sut.setCaptureText(false)
        try await sut.save(withText)

        XCTAssertEqual(store.messages, [.insert([withText]), .removeCapturedText, .insert([withoutText])])
    }

    func test_setCaptureTextOff_deliversHowManyEventsHadText() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: true))
        store.stub { $0.removal = .success(3) }

        let removed = try await sut.setCaptureText(false)

        XCTAssertEqual(removed, 3)
    }

    func test_setCaptureTextOff_deliversTheStoresErrorAndStillLeavesTextOutOfLaterSaves() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: true))
        store.stub { $0.removal = .failure(anyError()) }

        await assertThrowsAnyError { try await sut.setCaptureText(false) }
        try await sut.save(requestWithText())

        XCTAssertEqual(store.messages, [.removeCapturedText, .insert([requestWithoutText()])])
    }

    func test_setCaptureTextOn_removesNothingAndKeepsTextFromLaterSaves() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: false))
        let withText = requestWithText()

        let removed = try await sut.setCaptureText(true)
        try await sut.save(withText)

        XCTAssertEqual(removed, 0)
        XCTAssertEqual(store.messages, [.insert([withText])])
    }
}

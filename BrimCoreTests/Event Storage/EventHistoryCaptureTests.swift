import BrimCore
import XCTest

@MainActor
final class EventHistoryCaptureTests: XCTestCase {
    func test_removeCapturedText_removesTheStoredTextAfterEarlierSaves() async throws {
        let (sut, store) = makeEventHistory()
        let withText = requestWithText()

        try await sut.save(withText)
        try await sut.removeCapturedText()

        XCTAssertEqual(store.messages, [.insert([withText]), .removeCapturedText])
    }

    func test_removeCapturedText_deliversHowManyEventsHadText() async throws {
        let (sut, store) = makeEventHistory()
        store.stub { $0.removal = .success(3) }

        let removed = try await sut.removeCapturedText()

        XCTAssertEqual(removed, 3)
    }

    func test_removeCapturedText_deliversTheStoresError() async {
        let (sut, store) = makeEventHistory()
        store.stub { $0.removal = .failure(anyError()) }

        await assertThrowsAnyError { try await sut.removeCapturedText() }
    }
}

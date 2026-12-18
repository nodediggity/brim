import BrimCore
import XCTest

@MainActor
final class EventHistorySavingTests: XCTestCase {
    func test_init_asksNothingOfTheStore() {
        let (_, store) = makeEventHistory()

        XCTAssertEqual(store.messages, [])
    }

    func test_deleteAll_deletesEveryStoredEvent() async throws {
        let (sut, store) = makeEventHistory()

        try await sut.deleteAll()

        XCTAssertEqual(store.messages, [.deleteAll])
    }

    func test_save_insertsTheEventAsGiven() async throws {
        let (sut, store) = makeEventHistory()
        let event = requestWithText()

        try await sut.save(event)

        XCTAssertEqual(store.messages, [.insert([event])])
    }

    func test_save_deliversTheStoresError() async {
        let (sut, store) = makeEventHistory()
        store.stub { $0.insertion = .failure(anyError()) }

        await assertThrowsAnyError { try await sut.save(makeEvent(makeSessionStarted("4242-1"))) }
    }
}

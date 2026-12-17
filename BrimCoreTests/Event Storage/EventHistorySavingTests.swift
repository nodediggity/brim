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

    func test_save_insertsEventsFromEverySource() async throws {
        let (sut, store) = makeEventHistory()
        let fromLog = makeEvent(makeSessionStarted("4242-1"), source: .log)
        let fromProbe = makeEvent(makeRequestStarted("4242-1", "4242-1-1"), source: .probe)
        let fromTrace = makeEvent(makeRequestStarted("4242-1", "4242-1-2"), source: .trace)

        try await sut.save(fromLog)
        try await sut.save(fromProbe)
        try await sut.save(fromTrace)

        XCTAssertEqual(store.messages, [.insert([fromLog]), .insert([fromProbe]), .insert([fromTrace])])
    }

    func test_save_doesNotStoreUnknownTypes() async throws {
        let (sut, store) = makeEventHistory()

        try await sut.save(makeEvent(.unknown(type: "session.paused")))

        XCTAssertEqual(store.messages, [])
    }

    func test_save_removesCapturedTextWhenCaptureIsOff() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: false))

        try await sut.save(requestWithText())

        XCTAssertEqual(store.messages, [.insert([requestWithoutText()])])
    }

    func test_save_keepsCapturedTextWhenCaptureIsOn() async throws {
        let (sut, store) = makeEventHistory(policy: StoragePolicy(captureText: true))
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

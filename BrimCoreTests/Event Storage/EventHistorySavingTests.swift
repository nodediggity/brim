import XCTest
import BrimCore

final class EventHistorySavingTests: XCTestCase {
    func test_init_asksNothingOfTheStore() {
        let (_, store) = makeSUT()

        XCTAssertEqual(store.messages, [])
    }

    func test_save_insertsEventsFromLiveSources() async throws {
        let (sut, store) = makeSUT()
        let fromLog = makeEvent(makeSessionStarted("4242-1"), source: .log)
        let fromProbe = makeEvent(makeRequestStarted("4242-1", "4242-1-1"), source: .probe)

        try await sut.save(fromLog)
        try await sut.save(fromProbe)

        XCTAssertEqual(store.messages, [.insert([fromLog]), .insert([fromProbe])])
    }

    func test_save_doesNotStoreDemoEvents() async throws {
        let (sut, store) = makeSUT()

        try await sut.save(makeEvent(makeSessionStarted("4242-1"), source: .demo))

        XCTAssertEqual(store.messages, [])
    }

    func test_save_doesNotStoreUnknownTypes() async throws {
        let (sut, store) = makeSUT()

        try await sut.save(makeEvent(.unknown(type: "session.paused")))

        XCTAssertEqual(store.messages, [])
    }

    func test_save_removesCapturedTextWhenCaptureIsOff() async throws {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: false))

        try await sut.save(makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90), text: .init(prompt: "Hi"))))

        XCTAssertEqual(store.messages, [.insert([makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90)))])])
    }

    func test_save_keepsCapturedTextWhenCaptureIsOn() async throws {
        let (sut, store) = makeSUT(policy: StoragePolicy(captureText: true))
        let event = makeEvent(makeRequestCompleted("4242-1", "4242-1-1", usage: total(90), text: .init(prompt: "Hi")))

        try await sut.save(event)

        XCTAssertEqual(store.messages, [.insert([event])])
    }

    func test_save_deliversTheStoresError() async {
        let (sut, store) = makeSUT()
        store.stub { $0.insertError = anyError() }

        do {
            try await sut.save(makeEvent(makeSessionStarted("4242-1")))
            XCTFail("Expected the store's error")
        } catch {
            XCTAssertEqual(error as? AnyError, anyError())
        }
    }

    // MARK: - Helpers

    private func makeSUT(policy: StoragePolicy = StoragePolicy(), file: StaticString = #filePath, line: UInt = #line) -> (sut: EventHistory, store: EventStoreSpy) {
        let store = EventStoreSpy()
        let sut = EventHistory(store: store, policy: policy)
        addTeardownBlock { [weak sut, weak store] in
            XCTAssertNil(sut, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
            XCTAssertNil(store, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
        }
        return (sut, store)
    }
}

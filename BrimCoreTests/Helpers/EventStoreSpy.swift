import BrimCore
import Dispatch
import Synchronization

/// Records what is asked of the store, and answers with stubbed results.
final class EventStoreSpy: EventStore {
    enum Message: Equatable {
        case insert([Event])
        case retrieve(since: Double)
        case deleteEvents(before: Double)
        case deleteAll
        case removeCapturedText
    }

    struct Stubs {
        var insertion: Result<Void, any Error> = .success(())
        var retrieval: Result<StoredEvents, any Error> = .success(StoredEvents(events: []))
        var deletion: Result<Void, any Error> = .success(())
        var removal: Result<Int, any Error> = .success(0)
    }

    private let state = SpyRecord<(messages: [Message], stubs: Stubs)>(([], Stubs()))
    private let retrievalGate = Mutex<DispatchSemaphore?>(nil)

    var messages: [Message] { state.value.messages }

    /// Waits until what has been asked of the store meets `condition`.
    func waitUntil(
        _ description: String = "the store to be asked", file: StaticString = #filePath, line: UInt = #line,
        _ condition: @escaping @Sendable ([Message]) -> Bool
    ) async {
        await state.wait(until: { condition($0.messages) }, description, file: file, line: line)
    }

    func waitUntilInserted(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await waitUntil("\(count) events inserted", file: file, line: line) { $0.insertedEvents.count >= count }
    }

    /// The events of every insert asked for, failed or not, in order.
    var insertedEvents: [Event] { messages.insertedEvents }

    func stub(_ change: (inout Stubs) -> Void) {
        state.update { change(&$0.stubs) }
    }

    func insert(_ events: [Event]) throws { try record(.insert(events), \.insertion) }
    func retrieve(since timestamp: Double) throws -> StoredEvents {
        let result = Result { try record(.retrieve(since: timestamp), \.retrieval) }
        retrievalGate.withLock { $0 }?.wait()
        return try result.get()
    }

    /// Holds every retrieval, once recorded, until the returned closure is called.
    func holdRetrievals() -> @Sendable () -> Void {
        let gate = DispatchSemaphore(value: 0)
        retrievalGate.withLock { $0 = gate }
        return { [self] in
            retrievalGate.withLock { $0 = nil }
            for _ in 0..<8 { gate.signal() }
        }
    }
    func deleteEvents(before timestamp: Double) throws { try record(.deleteEvents(before: timestamp), \.deletion) }
    func deleteAll() throws { try record(.deleteAll, \.deletion) }
    func removeCapturedText() throws -> Int { try record(.removeCapturedText, \.removal) }

    private func record<T: Sendable>(_ message: Message, _ stub: KeyPath<Stubs, Result<T, any Error>>) throws -> T {
        try state.update {
            $0.messages.append(message)
            return $0.stubs[keyPath: stub]
        }.get()
    }
}

extension [EventStoreSpy.Message] {
    /// The events of every insert asked for, failed or not, in order.
    var insertedEvents: [Event] {
        flatMap { message -> [Event] in
            guard case .insert(let events) = message else { return [] }
            return events
        }
    }
}

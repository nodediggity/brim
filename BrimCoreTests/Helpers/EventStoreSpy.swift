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

    private let state = Mutex<(messages: [Message], stubs: Stubs)>(([], Stubs()))
    private let retrievalGate = Mutex<DispatchSemaphore?>(nil)

    var messages: [Message] { state.withLock { $0.messages } }

    /// The events of every insert asked for, failed or not, in order.
    var insertedEvents: [Event] {
        messages.flatMap { message -> [Event] in
            guard case .insert(let events) = message else { return [] }
            return events
        }
    }

    func stub(_ change: (inout Stubs) -> Void) {
        state.withLock { change(&$0.stubs) }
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
        try state.withLock {
            $0.messages.append(message)
            return $0.stubs[keyPath: stub]
        }.get()
    }
}

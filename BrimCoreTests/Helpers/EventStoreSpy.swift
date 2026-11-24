import BrimCore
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
        var insertError: (any Error)?
        var retrieval: Result<StoredEvents, any Error> = .success(StoredEvents(events: []))
        var deletionError: (any Error)?
        var removal: Result<Int, any Error> = .success(0)
    }

    private let state = Mutex<(messages: [Message], stubs: Stubs)>(([], Stubs()))

    var messages: [Message] { state.withLock { $0.messages } }

    func stub(_ change: (inout Stubs) -> Void) {
        state.withLock { change(&$0.stubs) }
    }

    func insert(_ events: [Event]) throws {
        let error = state.withLock { $0.messages.append(.insert(events)); return $0.stubs.insertError }
        if let error { throw error }
    }

    func retrieve(since timestamp: Double) throws -> StoredEvents {
        try state.withLock { $0.messages.append(.retrieve(since: timestamp)); return $0.stubs.retrieval }.get()
    }

    func deleteEvents(before timestamp: Double) throws {
        let error = state.withLock { $0.messages.append(.deleteEvents(before: timestamp)); return $0.stubs.deletionError }
        if let error { throw error }
    }

    func deleteAll() throws {
        let error = state.withLock { $0.messages.append(.deleteAll); return $0.stubs.deletionError }
        if let error { throw error }
    }

    func removeCapturedText() throws -> Int {
        try state.withLock { $0.messages.append(.removeCapturedText); return $0.stubs.removal }.get()
    }
}

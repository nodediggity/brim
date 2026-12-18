import BrimCore
import Synchronization
import XCTest

@MainActor
final class MenuBarGlyphViewSpy: MenuBarGlyphView {
    private(set) var glyphs: [MenuBarGlyph] = []

    func display(_ glyph: MenuBarGlyph) {
        glyphs.append(glyph)
    }
}

/// What a spy has recorded, which a test can wait on: a wait ends when the spy records what it waits for. The
/// timeout only stops a test that would otherwise hang.
final class SpyRecord<Value: Sendable>: Sendable {
    private struct Waiter {
        let condition: @Sendable (Value) -> Bool
        let expectation: XCTestExpectation
    }

    private let state: Mutex<(value: Value, waiters: [Waiter])>

    init(_ initial: Value) {
        state = Mutex((initial, []))
    }

    var value: Value { state.withLock { $0.value } }

    @discardableResult
    func update<Result>(_ change: (inout Value) -> Result) -> Result {
        let (result, met) = state.withLock { state in
            let result = change(&state.value)
            let value = state.value
            let met = state.waiters.filter { $0.condition(value) }
            state.waiters.removeAll { waiter in met.contains { $0.expectation === waiter.expectation } }
            return (result, met)
        }
        for waiter in met { waiter.expectation.fulfill() }
        return result
    }

    /// Fails unless the spy records a value meeting `condition` within five seconds; returns at once if it already has.
    func wait(
        until condition: @escaping @Sendable (Value) -> Bool, _ description: String = "the spy to record it",
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        let expectation = XCTestExpectation(description: description)
        let alreadyMet = state.withLock { state in
            guard !condition(state.value) else { return true }
            state.waiters.append(Waiter(condition: condition, expectation: expectation))
            return false
        }
        guard !alreadyMet else { return }
        if await XCTWaiter().fulfillment(of: [expectation], timeout: 5) != .completed {
            XCTFail("Timed out waiting for \(expectation.expectationDescription); recorded \(value)", file: file, line: line)
        }
    }
}

/// Suspends until the calling task is cancelled.
func suspendUntilCancelled() async {
    let (never, continuation) = AsyncStream<Never>.makeStream()
    await withTaskCancellationHandler {
        for await _ in never {}
    } onCancel: {
        continuation.finish()
    }
}

/// Whether `condition` holds within `timeout`, checking every few milliseconds.
@MainActor
func eventually(timeout: Duration = .seconds(5), _ condition: () async -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while await !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

/// Fails unless `condition` holds within `timeout`.
@MainActor
func assertEventually(timeout: Duration = .seconds(5), _ condition: () async -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
    let met = await eventually(timeout: timeout, condition)
    XCTAssertTrue(met, "condition not met within \(timeout)", file: file, line: line)
}

/// A stream whose elements the test sends, counting what its consumer takes: a consumer that asks for the next
/// element has handled the last one in full.
final class PulledStream<Element: Sendable>: Sendable {
    private struct State {
        var pending: [Element] = []
        var waiting: CheckedContinuation<Element?, Never>?
        var requests = 0
        var finished = false
    }

    private let record = SpyRecord(State())

    /// Only one consumer may read it.
    var stream: AsyncStream<Element> {
        AsyncStream(unfolding: { [self] in await next() }, onCancel: { [self] in finish() })
    }

    func send(_ element: Element) {
        let waiting = record.update { state -> CheckedContinuation<Element?, Never>? in
            guard !state.finished else { return nil }
            guard let waiting = state.waiting else {
                state.pending.append(element)
                return nil
            }
            state.waiting = nil
            return waiting
        }
        waiting?.resume(returning: element)
    }

    func finish() {
        let waiting = record.update { state in
            state.finished = true
            defer { state.waiting = nil }
            return state.waiting
        }
        waiting?.resume(returning: nil)
    }

    /// Waits until the consumer has asked for an element after taking `count` of them.
    func waitUntilTaken(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.requests > count }, "\(count) elements taken", file: file, line: line)
    }

    private func next() async -> Element? {
        await withCheckedContinuation { continuation in
            let ready: Element?? = record.update { state in
                state.requests += 1
                if !state.pending.isEmpty { return .some(state.pending.removeFirst()) }
                if state.finished { return .some(nil) }
                state.waiting = continuation
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
    }
}

/// A source whose events and health the test sends, recording how it is controlled.
final class EventSourceSpy: LogPredicateReceiving {
    let kind: Event.SourceKind
    private let sentEvents = PulledStream<Event>()
    private let sentHealth = PulledStream<SourceHealth>()
    private let recorded = SpyRecord<[Control]>([])

    enum Control: Equatable {
        case start, stop
        case predicate(String?)
    }

    init(kind: Event.SourceKind = .probe) {
        self.kind = kind
    }

    var events: AsyncStream<Event> { sentEvents.stream }
    var healthUpdates: AsyncStream<SourceHealth> { sentHealth.stream }
    var controls: [Control] { recorded.value }
    var startCount: Int { controls.filter { $0 == .start }.count }

    func start() async { recorded.update { $0.append(.start) } }
    func stop() async { recorded.update { $0.append(.stop) } }
    func setPredicateOverride(_ override: String?) async { recorded.update { $0.append(.predicate(override)) } }

    func send(_ event: Event) { sentEvents.send(event) }
    func send(_ health: SourceHealth) { sentHealth.send(health) }

    /// Waits until the consumer has taken `count` events in full.
    func waitUntilEventsTaken(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await sentEvents.waitUntilTaken(count, file: file, line: line)
    }

    func waitUntilHealthTaken(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await sentHealth.waitUntilTaken(count, file: file, line: line)
    }

    func waitUntilControls(_ expected: [Control], file: StaticString = #filePath, line: UInt = #line) async {
        await recorded.wait(until: { $0 == expected }, "controls \(expected)", file: file, line: line)
        XCTAssertEqual(controls, expected, file: file, line: line)
    }
}

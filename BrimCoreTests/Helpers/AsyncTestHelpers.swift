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
        until condition: @escaping @Sendable (Value) -> Bool, _ description: @autoclosure () -> String = "the spy to record it",
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        let expectation = XCTestExpectation(description: description())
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

/// A source whose events and health the test sends, counting its starts.
final class EventSourceSpy: LogPredicateReceiving {
    let kind: Event.SourceKind
    let events: AsyncStream<Event>
    let healthUpdates: AsyncStream<SourceHealth>
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private let recorded = Mutex<[Control]>([])

    enum Control: Equatable {
        case start, stop
        case predicate(String?)
    }

    init(kind: Event.SourceKind = .probe) {
        self.kind = kind
        (events, eventContinuation) = AsyncStream.makeStream()
        (healthUpdates, healthContinuation) = AsyncStream.makeStream()
    }

    var controls: [Control] { recorded.withLock { $0 } }
    var startCount: Int { controls.filter { $0 == .start }.count }

    func start() async { recorded.withLock { $0.append(.start) } }
    func stop() async { recorded.withLock { $0.append(.stop) } }
    func setPredicateOverride(_ override: String?) async { recorded.withLock { $0.append(.predicate(override)) } }

    func send(_ event: Event) { eventContinuation.yield(event) }
    func send(_ health: SourceHealth) { healthContinuation.yield(health) }
}

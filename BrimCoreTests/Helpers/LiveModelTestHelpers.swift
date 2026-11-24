import BrimCore
import Synchronization
import XCTest

@MainActor
final class MenuBarGlyphViewSpy: MenuBarGlyphView {
    private(set) var glyphs: [MenuBarGlyph] = []
    /// Every glyph displayed, as it is displayed.
    let displays: AsyncStream<MenuBarGlyph>
    private let continuation: AsyncStream<MenuBarGlyph>.Continuation

    init() {
        (displays, continuation) = AsyncStream.makeStream()
    }

    func display(_ glyph: MenuBarGlyph) {
        glyphs.append(glyph)
        continuation.yield(glyph)
    }
}

/// Whether `condition` holds within `timeout`, checking every few milliseconds.
@MainActor
func eventually(timeout: Duration = .seconds(1), _ condition: () async -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while await !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

/// Fails unless `condition` holds within `timeout`.
@MainActor
func assertEventually(timeout: Duration = .seconds(1), _ condition: () async -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
    let met = await eventually(timeout: timeout, condition)
    XCTAssertTrue(met, "condition not met within \(timeout)", file: file, line: line)
}

/// A source whose events and health the test sends, recording calls to `start()` and `stop()` in order.
/// One that holds its start doesn't finish `start()` until the test releases it.
final class EventSourceSpy: EventSource {
    enum Call: Equatable {
        case start
        case stop
    }

    let kind: Event.SourceKind
    let events: AsyncStream<Event>
    let healthUpdates: AsyncStream<SourceHealth>
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private let startGate: AsyncStream<Void>?
    private let startGateContinuation: AsyncStream<Void>.Continuation
    private let recorded = Mutex<[Call]>([])

    init(kind: Event.SourceKind = .probe, holdsStart: Bool = false) {
        self.kind = kind
        (events, eventContinuation) = AsyncStream.makeStream()
        (healthUpdates, healthContinuation) = AsyncStream.makeStream()
        let (gate, gateContinuation) = AsyncStream<Void>.makeStream()
        startGate = holdsStart ? gate : nil
        startGateContinuation = gateContinuation
    }

    var calls: [Call] { recorded.withLock { $0 } }
    var startCount: Int { calls.filter { $0 == .start }.count }
    var stopCount: Int { calls.filter { $0 == .stop }.count }

    func start() async {
        if let startGate {
            for await _ in startGate { break }
        }
        recorded.withLock { $0.append(.start) }
    }

    func stop() async { recorded.withLock { $0.append(.stop) } }

    func releaseStart() { startGateContinuation.yield() }

    func send(_ event: Event) { eventContinuation.yield(event) }
    func send(_ health: SourceHealth) { healthContinuation.yield(health) }
}

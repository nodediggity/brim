import BrimCore
import Synchronization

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
func eventually(timeout: Duration = .seconds(1), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

/// A source whose events and health the test sends, counting calls to `start()` and `stop()`.
final class EventSourceSpy: EventSource {
    private struct Calls {
        var starts = 0
        var stops = 0
    }

    let kind: Event.SourceKind
    let events: AsyncStream<Event>
    let healthUpdates: AsyncStream<SourceHealth>
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private let calls = Mutex(Calls())

    init(kind: Event.SourceKind = .probe) {
        self.kind = kind
        (events, eventContinuation) = AsyncStream.makeStream()
        (healthUpdates, healthContinuation) = AsyncStream.makeStream()
    }

    var startCount: Int { calls.withLock { $0.starts } }
    var stopCount: Int { calls.withLock { $0.stops } }

    func start() async { calls.withLock { $0.starts += 1 } }
    func stop() async { calls.withLock { $0.stops += 1 } }

    func send(_ event: Event) { eventContinuation.yield(event) }
    func send(_ health: SourceHealth) { healthContinuation.yield(health) }
}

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

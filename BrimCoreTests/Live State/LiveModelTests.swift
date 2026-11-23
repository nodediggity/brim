import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelTests: XCTestCase {
    func test_apply_showsTheEventsSessionOnTheMenuBar() {
        let (sut, view) = makeSUT()

        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))

        XCTAssertEqual(view.glyphs.last?.style, .ok)
        XCTAssertEqual(view.glyphs.last?.rows.map(\.text), ["—"])
        XCTAssertEqual(view.glyphs.last?.accessibilityLabel, "Notes, context use unknown.")
    }

    func test_apply_runsTheStoragePolicyFirst() {
        let (sut, _) = makeSUT()

        sut.apply(makeEvent(makeRequestCompleted("s1", "r1", text: .init(prompt: "secret")), origin: notes, timestamp: nowMs))

        let request = sut.aggregator.mostRecentlyActive?.requests.first
        XCTAssertNotNil(request)
        XCTAssertNil(request?.text, "Expected the text removed with capture off")
    }

    func test_apply_movesTheClockToALaterEvent() {
        let (sut, view) = makeSUT()

        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))
        sut.apply(makeEvent(makeSessionStarted("s2"), origin: notes, timestamp: nowMs + elevenMinutesMs))

        XCTAssertEqual(view.glyphs.last?.style, .ok, "Expected the first session idle at the later event's time")
        XCTAssertEqual(view.glyphs.last?.rows.count, 1)
    }

    func test_apply_tellsTheMenuBarOnlyWhenTheGlyphChanges() {
        let (sut, view) = makeSUT()

        sut.apply(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))
        sut.apply(makeEvent(makeRequestStarted("s1", "r1"), origin: notes, timestamp: nowMs + 1))

        XCTAssertEqual(view.glyphs.count, 1)
    }

    func test_consume_startsTheSourceAndAppliesItsEvents() async {
        let (sut, view) = makeSUT()
        let source = EventSourceSpy()

        sut.consume(source)
        source.send(makeEvent(makeSessionStarted("s1"), origin: notes, timestamp: nowMs))

        let glyphs = await collect(1, from: view.displays)
        XCTAssertEqual(glyphs.map(\.style), [.ok])
        XCTAssertEqual(source.startCount, 1)
    }

    // MARK: - Helpers

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var nowMs: Double { now.timeIntervalSince1970 * 1000 }
    private let elevenMinutesMs: Double = 660_000
    private let notes = Event.Origin(pid: 4242, process: "Notes")

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: LiveModel, view: MenuBarGlyphViewSpy) {
        let view = MenuBarGlyphViewSpy()
        let sut = LiveModel(menuBar: view, now: { [now] in now })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(view, file: file, line: line)
        return (sut, view)
    }
}

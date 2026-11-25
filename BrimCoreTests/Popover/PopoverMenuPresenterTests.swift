import BrimCore
import XCTest

final class PopoverMenuPresenterTests: XCTestCase {
    func test_map_offersToStartTheDemoAndCantStopItWhileNoneRuns() {
        let sut = map(isDemoRunning: false)

        XCTAssertEqual(sut.debugTitle, "Debug")
        XCTAssertEqual(sut.startDemoTitle, "Start Demo")
        XCTAssertEqual(sut.stopDemoTitle, "Stop Demo")
        XCTAssertFalse(sut.canStopDemo)
        XCTAssertEqual(sut.quitTitle, "Quit Brim")
    }

    func test_map_offersToRestartOrStopTheDemoWhileOneRuns() {
        let sut = map(isDemoRunning: true)

        XCTAssertEqual(sut.startDemoTitle, "Restart Demo")
        XCTAssertTrue(sut.canStopDemo)
    }

    func test_map_saysThereIsNoLatencyBeforeTheFirstLiveEvent() {
        XCTAssertEqual(map().latency, "Event latency: no live events yet")
    }

    func test_map_givesTheLatencysPercentilesInWholeMilliseconds() {
        var latency = LatencyStatistics()
        ((1...10).map(Double.init) + [12.7]).forEach { latency.add($0) }

        XCTAssertEqual(map(latency: latency).latency, "Event latency p50 6 ms · p95 12 ms (n=11)")
    }

    func test_map_givesALatencyTooLargeForAnIntegerWithoutTrapping() {
        var latency = LatencyStatistics()
        latency.add(1e300)

        XCTAssertTrue(map(latency: latency).latency.hasPrefix("Event latency p50 1"))
    }

    // MARK: - Helpers

    private func map(isDemoRunning: Bool = false, latency: LatencyStatistics = LatencyStatistics()) -> PopoverMenuViewModel {
        PopoverMenuPresenter.map(isDemoRunning: isDemoRunning, latency: latency, locale: Locale(identifier: "en_US"))
    }
}

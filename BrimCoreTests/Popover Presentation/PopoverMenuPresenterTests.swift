import BrimCore
import XCTest

final class PopoverMenuPresenterTests: XCTestCase {
    func test_map_namesTheRows() {
        let sut = map()

        XCTAssertEqual(sut.openInspectorTitle, "Open Inspector")
        XCTAssertEqual(sut.compareTitle, "Compare Runs…")
        XCTAssertEqual(sut.compareToolTip, "Compare two runs, e.g. before and after a prompt change.")
        XCTAssertEqual(sut.exportTitle, "Export Session…")
        XCTAssertEqual(sut.exportToolTip, "Save this session's events and a readable summary.")
        XCTAssertEqual(sut.settingsTitle, "Settings…")
        XCTAssertEqual(sut.debugTitle, "Debug")
        XCTAssertEqual(sut.quitTitle, "Quit Brim")
    }

    func test_map_offersTheInspectorOnlyWithASessionToInspect() {
        XCTAssertTrue(map(canOpenInspector: true).canOpenInspector)
        XCTAssertFalse(map(canOpenInspector: false).canOpenInspector)
    }

    func test_map_offersExportWithTheInspectorsSession() {
        XCTAssertTrue(map(canOpenInspector: true).canExport)
        XCTAssertFalse(map(canOpenInspector: false).canExport)
    }

    func test_map_offersCompareOnlyWithTwoRunsToCompare() {
        XCTAssertTrue(map(canCompare: true).canCompare)
        XCTAssertFalse(map(canCompare: false).canCompare)
    }

    func test_map_saysThereIsNoLatencyBeforeTheFirstLiveEvent() {
        XCTAssertEqual(map().latency, "Event latency: no live events yet")
    }

    func test_map_givesTheLatencysPercentilesInWholeMilliseconds() {
        var latency = LatencyStatistics()
        for value in (1...10).map(Double.init) + [12.7] { latency.add(value) }

        XCTAssertEqual(map(latency: latency).latency, "Event latency p50 6 ms · p95 12 ms (n=11)")
    }

    func test_map_givesALatencyTooLargeForAnIntegerWithoutTrapping() {
        var latency = LatencyStatistics()
        latency.add(1e300)

        XCTAssertTrue(map(latency: latency).latency.hasPrefix("Event latency p50 1"))
    }

    // MARK: - Helpers

    private func map(latency: LatencyStatistics = LatencyStatistics(), canOpenInspector: Bool = true, canCompare: Bool = true) -> PopoverMenuViewModel
    {
        PopoverMenuPresenter.map(latency: latency, canOpenInspector: canOpenInspector, canCompare: canCompare, locale: Locale(identifier: "en_US"))
    }
}

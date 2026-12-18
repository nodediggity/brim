import BrimCore
import XCTest

final class LatencyStatisticsTests: XCTestCase {
    func test_percentile_givesNoneWithoutSamples() {
        let sut = LatencyStatistics()

        XCTAssertNil(sut.percentiles([50])?.first)
        XCTAssertEqual(sut.count, 0)
    }

    func test_percentile_takesTheNearestRank() {
        var sut = LatencyStatistics()

        for value in (1...10).shuffled() { sut.add(Double(value)) }

        XCTAssertEqual(sut.percentiles([50])?.first, 5)
        XCTAssertEqual(sut.percentiles([95])?.first, 10)
        XCTAssertEqual(sut.percentiles([0])?.first, 1)
        XCTAssertEqual(sut.percentiles([100])?.first, 10)
    }

    func test_add_keepsOnlyTheLatestSamples() {
        var sut = LatencyStatistics()

        for value in 1...600 { sut.add(Double(value)) }

        XCTAssertEqual(sut.count, 500)
        XCTAssertEqual(sut.percentiles([0])?.first, 101)
        XCTAssertEqual(sut.percentiles([100])?.first, 600)
    }

    func test_percentiles_giveEachAsPercentileDoes() {
        var sut = LatencyStatistics()
        for value in [7, 3, 10, 1, 5] { sut.add(Double(value)) }

        XCTAssertEqual(sut.percentiles([50, 95]), [5, 10])
        XCTAssertNil(LatencyStatistics().percentiles([50, 95]))
    }

    func test_add_ignoresSamplesThatAreNotFinite() {
        var sut = LatencyStatistics()

        sut.add(.nan)
        sut.add(.infinity)

        XCTAssertEqual(sut.count, 0)
    }
}

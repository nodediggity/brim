import BrimCore
import XCTest

final class LatencyStatisticsTests: XCTestCase {
    func test_percentile_givesNoneWithoutSamples() {
        let sut = LatencyStatistics()

        XCTAssertNil(sut.percentile(50))
        XCTAssertEqual(sut.count, 0)
    }

    func test_percentile_takesTheNearestRank() {
        var sut = LatencyStatistics()

        (1...10).shuffled().forEach { sut.add(Double($0)) }

        XCTAssertEqual(sut.percentile(50), 5)
        XCTAssertEqual(sut.percentile(95), 10)
        XCTAssertEqual(sut.percentile(0), 1)
        XCTAssertEqual(sut.percentile(100), 10)
    }

    func test_add_keepsOnlyTheLatestSamples() {
        var sut = LatencyStatistics(capacity: 500)

        (1...600).forEach { sut.add(Double($0)) }

        XCTAssertEqual(sut.count, 500)
        XCTAssertEqual(sut.percentile(0), 101)
        XCTAssertEqual(sut.percentile(100), 600)
    }

    func test_add_ignoresSamplesThatAreNotFinite() {
        var sut = LatencyStatistics()

        sut.add(.nan)
        sut.add(.infinity)

        XCTAssertEqual(sut.count, 0)
    }
}

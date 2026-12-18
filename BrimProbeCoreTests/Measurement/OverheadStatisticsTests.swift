import BrimProbeCore
import XCTest

final class OverheadStatisticsTests: XCTestCase {
    func test_percentile_isTheNearestRank() {
        let sut = makeStatistics((1...100).map(Double.init))

        XCTAssertEqual(sut.percentile(0), 1)
        XCTAssertEqual(sut.percentile(50), 50)
        XCTAssertEqual(sut.percentile(95), 95)
        XCTAssertEqual(sut.percentile(100), 100)
    }

    func test_percentile_roundsTheRankUp() {
        let sut = makeStatistics([40, 10, 30, 20])

        XCTAssertEqual(sut.percentile(25), 10)
        XCTAssertEqual(sut.percentile(50), 20)
        XCTAssertEqual(sut.percentile(51), 30)
    }

    func test_percentile_outsideZeroToAHundredIsTheLeastOrTheMost() {
        let sut = makeStatistics([3, 1, 2])

        XCTAssertEqual(sut.percentile(-10), 1)
        XCTAssertEqual(sut.percentile(150), 3)
    }

    func test_percentile_ofNotANumberIsNothing() {
        XCTAssertNil(makeStatistics([1, 2]).percentile(.nan))
    }

    func test_percentile_ofAnInfinityIsTheLeastOrTheMost() {
        let sut = makeStatistics([3, 1, 2])

        XCTAssertEqual(sut.percentile(-.infinity), 1)
        XCTAssertEqual(sut.percentile(.infinity), 3)
        XCTAssertEqual(sut.percentile(1e300), 3)
    }

    func test_percentile_withoutSamplesIsNothing() {
        XCTAssertNil(OverheadStatistics().percentile(50))
    }

    func test_add_keepsOnlyTheThousandMostRecentSamples() {
        var sut = makeStatistics([10_000] + (1...1_000).map(Double.init))
        XCTAssertEqual(sut.count, 1_000)
        XCTAssertEqual(sut.percentile(0), 1)
        XCTAssertEqual(sut.percentile(100), 1_000)

        for value: Double in [1_001, 1_002] { sut.add(value) }

        XCTAssertEqual(sut.count, 1_000)
        XCTAssertEqual(sut.percentile(0), 3)
        XCTAssertEqual(sut.percentile(100), 1_002)
    }

    func test_add_ignoresValuesThatAreNotFinite() {
        let sut = makeStatistics([.nan, 2, .infinity, -.infinity, 1])

        XCTAssertEqual(sut.count, 2)
        XCTAssertEqual(sut.percentile(100), 2)
    }

    // MARK: - Helpers

    private func makeStatistics(_ samples: [Double]) -> OverheadStatistics {
        var statistics = OverheadStatistics()
        for sample in samples { statistics.add(sample) }
        return statistics
    }
}

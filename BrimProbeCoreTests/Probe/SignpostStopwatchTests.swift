import BrimProbeCore
import XCTest

final class SignpostStopwatchTests: XCTestCase {
    func test_time_runsTheWork() {
        let sut = makeSUT()
        var ran = false

        _ = sut.time("register") { ran = true }

        XCTAssertTrue(ran)
    }

    func test_time_givesTheWorksWallAndCPUTime() {
        let sut = makeSUT()

        // Timed by the clock the stopwatch reads, as the wall clock can be slewed.
        let taken = sut.time("register") {
            let end = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) + 5_000_000
            while clock_gettime_nsec_np(CLOCK_UPTIME_RAW) < end {}
        }

        XCTAssertGreaterThanOrEqual(taken.wall, 5)
        XCTAssertGreaterThan(taken.cpu, 0, "Expected the busy wait to use the thread's CPU")
        XCTAssertLessThanOrEqual(taken.cpu, taken.wall + 1)
    }

    func test_time_countsNoCPUTimeForAWait() {
        let sut = makeSUT()

        let taken = sut.time("deallocation") { Thread.sleep(forTimeInterval: 0.01) }

        XCTAssertGreaterThanOrEqual(taken.wall, 10)
        XCTAssertLessThan(taken.cpu, 2)
    }

    // MARK: - Helpers

    private func makeSUT() -> SignpostStopwatch {
        SignpostStopwatch()
    }
}

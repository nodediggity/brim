import BrimProbeCore
import XCTest

final class SignpostStopwatchTests: XCTestCase {
    func test_time_runsTheWorkAndGivesItsWallAndCPUTime() {
        let sut = SignpostStopwatch()
        var ran = false

        let taken = sut.time("register") {
            ran = true
            let end = Date() + 0.005
            while Date() < end {}
        }

        XCTAssertTrue(ran)
        XCTAssertGreaterThanOrEqual(taken.wall, 5)
        XCTAssertGreaterThan(taken.cpu, 0, "Expected the busy wait to use the thread's CPU")
        XCTAssertLessThanOrEqual(taken.cpu, taken.wall + 1)
    }

    func test_time_countsNoCPUTimeForAWait() {
        let sut = SignpostStopwatch()

        let taken = sut.time("deallocation") { Thread.sleep(forTimeInterval: 0.01) }

        XCTAssertGreaterThanOrEqual(taken.wall, 10)
        XCTAssertLessThan(taken.cpu, 2)
    }
}

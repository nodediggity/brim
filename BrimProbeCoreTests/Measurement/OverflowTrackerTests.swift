import BrimProbeCore
import XCTest

final class OverflowTrackerTests: XCTestCase {
    func test_take_givesTheOverflowToTheNextRequestToEndWithoutUsageOnce() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1, tokenCount: 4_089, contextSize: 4_096), requestsInFlight: 1)

        XCTAssertEqual(
            sut.take(requestStartedAt: time(0.9), endedAt: time(1.01), hadUsage: false), overflow(at: 1, tokenCount: 4_089, contextSize: 4_096))
        XCTAssertNil(sut.take(requestStartedAt: time(0.8), endedAt: time(1.02), hadUsage: false), "Expected the overflow to be given once")
    }

    func test_record_isIgnoredWithNoRequestInFlight() {
        var sut = OverflowTracker()

        sut.record(overflow(at: 1), requestsInFlight: 0)

        XCTAssertNil(sut.take(requestStartedAt: time(0.9), endedAt: time(1.01), hadUsage: false))
    }

    func test_take_leavesTheOverflowForAnotherRequestWhenThisOneHadUsage() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1, tokenCount: 5_000), requestsInFlight: 2)

        XCTAssertNil(sut.take(requestStartedAt: time(0.5), endedAt: time(1.005), hadUsage: true))
        XCTAssertEqual(sut.take(requestStartedAt: time(0.8), endedAt: time(1.01), hadUsage: false), overflow(at: 1, tokenCount: 5_000))
    }

    func test_record_keepsOnlyTheNewest() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1), requestsInFlight: 1)
        sut.record(overflow(at: 1.002, tokenCount: 4_089), requestsInFlight: 1)

        XCTAssertEqual(sut.take(requestStartedAt: time(0.9), endedAt: time(1.01), hadUsage: false), overflow(at: 1.002, tokenCount: 4_089))
    }

    func test_take_dropsAnOverflowFromBeforeTheRequestStarted() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1), requestsInFlight: 1)

        XCTAssertNil(sut.take(requestStartedAt: time(1.5), endedAt: time(2), hadUsage: false))
        XCTAssertNil(sut.take(requestStartedAt: nil, endedAt: time(2.1), hadUsage: false), "Expected the overflow to be dropped")
    }

    func test_take_keepsAnOverflowThrownAfterTheRequestEndedForALaterOne() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 2), requestsInFlight: 1)

        XCTAssertNil(sut.take(requestStartedAt: nil, endedAt: time(1.5), hadUsage: false))
        XCTAssertEqual(sut.take(requestStartedAt: time(1.8), endedAt: time(2.1), hadUsage: false), overflow(at: 2))
    }

    func test_take_givesAnOverflowThrownAsTheRequestEnded() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1.5), requestsInFlight: 1)

        XCTAssertEqual(sut.take(requestStartedAt: time(1), endedAt: time(1.5), hadUsage: false), overflow(at: 1.5))
    }

    func test_take_givesAnOverflowThrownAsTheRequestStarted() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1), requestsInFlight: 1)

        XCTAssertEqual(sut.take(requestStartedAt: time(1), endedAt: time(1.5), hadUsage: false), overflow(at: 1))
    }

    func test_take_dropsAnOverflowOlderThanFiveSeconds() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1), requestsInFlight: 1)

        XCTAssertNil(sut.take(requestStartedAt: nil, endedAt: time(6.001), hadUsage: false))
    }

    func test_take_givesAnOverflowFiveSecondsOld() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1), requestsInFlight: 1)

        XCTAssertEqual(sut.take(requestStartedAt: nil, endedAt: time(6), hadUsage: false), overflow(at: 1))
    }

    func test_take_honoursAnotherMaximumAge() {
        var sut = OverflowTracker(maxAge: 1)
        sut.record(overflow(at: 1), requestsInFlight: 1)

        XCTAssertNil(sut.take(requestStartedAt: nil, endedAt: time(2.001), hadUsage: false))
    }

    func test_take_givesTheOverflowWhenTheRequestsStartIsUnknown() {
        var sut = OverflowTracker()
        sut.record(overflow(at: 1), requestsInFlight: 1)

        XCTAssertEqual(sut.take(requestStartedAt: nil, endedAt: time(1.02), hadUsage: false), overflow(at: 1))
    }

    // MARK: - Helpers

    private func time(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + seconds)
    }

    private func overflow(at seconds: TimeInterval, tokenCount: Int? = nil, contextSize: Int? = nil) -> OverflowTracker.Overflow {
        OverflowTracker.Overflow(tokenCount: tokenCount, contextSize: contextSize, at: time(seconds))
    }
}

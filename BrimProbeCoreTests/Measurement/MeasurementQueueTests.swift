import BrimProbeCore
import XCTest

final class MeasurementQueueTests: XCTestCase {
    private typealias Queue = MeasurementQueue<String, String, Int>

    func test_submit_startsAtOnceWhenNothingRuns() {
        var sut = Queue()

        XCTAssertEqual(sut.submit("a", item: "a1", fingerprint: 1), job("a", "a1", 1))
    }

    func test_finish_startsOneAtATimeInTheOrderSubmitted() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)

        XCTAssertNil(sut.submit("b", item: "b1", fingerprint: 1))
        XCTAssertNil(sut.submit("c", item: "c1", fingerprint: 1))
        XCTAssertEqual(sut.finish(measured: true), job("b", "b1", 1))
        XCTAssertEqual(sut.finish(measured: true), job("c", "c1", 1))
        XCTAssertNil(sut.finish(measured: true))
        XCTAssertEqual(sut.submit("d", item: "d1", fingerprint: 1), job("d", "d1", 1))
    }

    func test_submit_keepsOnlyAWaitingSessionsNewestSnapshotInItsPlace() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        _ = sut.submit("b", item: "b1", fingerprint: 1)
        _ = sut.submit("c", item: "c1", fingerprint: 1)

        _ = sut.submit("b", item: "b2", fingerprint: 2)

        XCTAssertEqual(sut.finish(measured: true), job("b", "b2", 2))
        XCTAssertEqual(sut.finish(measured: true), job("c", "c1", 1))
        XCTAssertNil(sut.finish(measured: true))
    }

    func test_waitingCount_isTheSessionsWithASnapshotWaiting() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        _ = sut.submit("b", item: "b1", fingerprint: 1)
        _ = sut.submit("b", item: "b2", fingerprint: 2)
        _ = sut.submit("c", item: "c1", fingerprint: 1)

        XCTAssertEqual(sut.waitingCount, 2)
        _ = sut.finish(measured: true)
        XCTAssertEqual(sut.waitingCount, 1)
    }

    func test_submit_skipsATranscriptAlreadyMeasured() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        _ = sut.finish(measured: true)

        XCTAssertNil(sut.submit("a", item: "a1 again", fingerprint: 1))
        XCTAssertEqual(sut.submit("a", item: "a2", fingerprint: 2), job("a", "a2", 2))
    }

    func test_submit_skipsTheTranscriptRunningAndLetsANewerOneWait() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)

        XCTAssertNil(sut.submit("a", item: "a1 again", fingerprint: 1))
        XCTAssertNil(sut.finish(measured: true), "Expected nothing waiting")
        _ = sut.submit("a", item: "a2", fingerprint: 2)
        XCTAssertNil(sut.submit("a", item: "a3", fingerprint: 3))
        XCTAssertEqual(sut.finish(measured: true), job("a", "a3", 3))
    }

    func test_submit_ofTheTranscriptRunningDropsTheSessionsWaitingSnapshot() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        _ = sut.submit("a", item: "a2", fingerprint: 2)

        XCTAssertNil(sut.submit("a", item: "a1 again", fingerprint: 1))

        XCTAssertNil(sut.finish(measured: true))
    }

    func test_finish_withoutAMeasurementLetsTheSameTranscriptBeTriedAgain() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        _ = sut.finish(measured: false)

        XCTAssertEqual(sut.submit("a", item: "a1", fingerprint: 1), job("a", "a1", 1))
    }

    func test_forget_stillRunsAnEndedSessionsSnapshotThenForgetsIt() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        _ = sut.submit("b", item: "b1", fingerprint: 1)

        sut.forget("b")
        sut.forget("a")

        XCTAssertEqual(sut.finish(measured: true), job("b", "b1", 1))
        XCTAssertNil(sut.finish(measured: true))
        XCTAssertEqual(sut.submit("a", item: "a1", fingerprint: 1), job("a", "a1", 1))
        _ = sut.finish(measured: true)
        XCTAssertEqual(sut.submit("b", item: "b1", fingerprint: 1), job("b", "b1", 1))
    }

    func test_forget_ofAnIdleSessionForgetsWhatWasMeasured() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        _ = sut.finish(measured: true)

        sut.forget("a")

        XCTAssertEqual(sut.submit("a", item: "a1", fingerprint: 1), job("a", "a1", 1))
    }

    func test_forget_whileASnapshotRunsAndAnotherWaitsRunsBothThenForgetsThem() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        _ = sut.submit("a", item: "a2", fingerprint: 2)

        sut.forget("a")

        XCTAssertEqual(sut.finish(measured: true), job("a", "a2", 2))
        XCTAssertNil(sut.finish(measured: true))
        XCTAssertEqual(sut.submit("a", item: "a1", fingerprint: 1), job("a", "a1", 1))
        _ = sut.finish(measured: true)
        XCTAssertEqual(sut.submit("a", item: "a2", fingerprint: 2), job("a", "a2", 2))
    }

    func test_forget_thenAKeyUsedAgainSkipsWhatItMeasured() {
        var sut = Queue()
        _ = sut.submit("a", item: "a1", fingerprint: 1)
        sut.forget("a")
        _ = sut.finish(measured: true)

        _ = sut.submit("a", item: "a2", fingerprint: 2)
        _ = sut.finish(measured: true)

        XCTAssertNil(sut.submit("a", item: "a2 again", fingerprint: 2))
    }

    // MARK: - Helpers

    private func job(_ key: String, _ item: String, _ fingerprint: Int) -> Queue.Job {
        Queue.Job(key: key, item: item, fingerprint: fingerprint)
    }
}

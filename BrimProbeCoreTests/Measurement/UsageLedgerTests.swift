import BrimProbeCore
import XCTest

final class UsageLedgerTests: XCTestCase {
    func test_record_givesEachRequestTheDifferenceFromThePreviousSnapshot() {
        var sut = UsageLedger()

        XCTAssertEqual(sut.record(request: 1, snapshot(89, 39, ended: 1)), usage(89, 39))
        XCTAssertEqual(sut.record(request: 2, snapshot(232, 72, cached: 80, ended: 2)), usage(143, 33, cached: 80))
        XCTAssertEqual(sut.record(request: 3, snapshot(423, 113, cached: 200, ended: 3)), usage(191, 41, cached: 120))
    }

    func test_record_countsARequestThatOnlyAddedOutput() {
        var sut = UsageLedger()
        _ = sut.record(request: 1, snapshot(89, 39, ended: 1))

        XCTAssertEqual(sut.record(request: 2, snapshot(89, 50, ended: 2)), usage(0, 11))
    }

    func test_record_takesUnchangedUsageForAFailedRequest() {
        var sut = UsageLedger()

        XCTAssertEqual(sut.record(request: 1, snapshot(738, 400, ended: 1)), usage(738, 400))
        XCTAssertEqual(sut.record(request: 2, snapshot(738, 400, ended: 2)), .unchanged)
        XCTAssertEqual(sut.record(request: 3, snapshot(1_000, 420, ended: 3)), usage(262, 20))
    }

    func test_record_leavesASnapshotReadAfterTheNextRequestEndedToTheRequestReadInTime() {
        var sut = UsageLedger()

        XCTAssertEqual(sut.record(request: 1, snapshot(222, 58, ended: 2)), .unattributed)
        XCTAssertEqual(sut.record(request: 2, snapshot(396, 95, ended: 3)), .unattributed)
        XCTAssertEqual(sut.record(request: 3, snapshot(396, 95, ended: 3)), usage(396, 95, .estimated))
        XCTAssertEqual(sut.record(request: 4, snapshot(901, 163, ended: 5)), .unattributed)
        XCTAssertEqual(sut.record(request: 5, snapshot(901, 163, ended: 5)), usage(505, 68, .estimated))
        XCTAssertEqual(sut.record(request: 6, snapshot(1_000, 200, ended: 6)), usage(99, 37))
    }

    func test_record_isExactAgainOnceTheSharedUsageIsGiven() {
        var sut = UsageLedger()

        XCTAssertEqual(sut.record(request: 1, snapshot(222, 58, ended: 2)), .unattributed)
        XCTAssertEqual(sut.record(request: 2, snapshot(222, 58, ended: 2)), usage(222, 58, .estimated))
        XCTAssertEqual(sut.record(request: 3, snapshot(396, 95, ended: 3)), usage(174, 37))
    }

    func test_record_takesALateSnapshotWithoutNewUsageForAFailedRequest() {
        var sut = UsageLedger()
        _ = sut.record(request: 1, snapshot(89, 39, ended: 1))

        XCTAssertEqual(sut.record(request: 2, snapshot(89, 39, ended: 3)), .unchanged)
        XCTAssertEqual(sut.record(request: 3, snapshot(89, 39, ended: 3)), .unchanged)
        XCTAssertEqual(sut.record(request: 4, snapshot(100, 40, ended: 4)), usage(11, 1))
    }

    // MARK: - Helpers

    private func snapshot(_ input: Int, _ output: Int, cached: Int = 0, ended: Int) -> UsageLedger.Snapshot {
        UsageLedger.Snapshot(usage: .init(input: input, cached: cached, output: output), requestsEnded: ended)
    }

    private func usage(_ input: Int, _ output: Int, cached: Int = 0, _ exactness: ProbeEvent.Usage.Exactness = .exact) -> UsageLedger.Reading {
        .usage(ProbeEvent.Usage(input: input, cached: cached, output: output, total: input + output, exactness: exactness))
    }
}

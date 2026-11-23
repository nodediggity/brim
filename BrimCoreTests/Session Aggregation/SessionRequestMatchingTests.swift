import XCTest
import BrimCore

final class SessionRequestMatchingTests: XCTestCase {
    func test_isSameRequest_matchesAnotherSourcesRequestStartingWithinTheWindow() {
        let probe = makeRequest(startedAt: 1000, from: .probe)

        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 1300, from: .log)))
        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 700, from: .log)))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 1301, from: .log)))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 699, from: .log)))
    }

    func test_isSameRequest_matchesRequestsCompletingWithinTheWindowWhenTheirStartsAreFarApart() {
        let probe = makeRequest(startedAt: 1000, completedAt: 3000, from: .probe)

        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 2000, completedAt: 3300, from: .log)))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 2000, completedAt: 3301, from: .log)))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 2000, from: .log)))
    }

    func test_isSameRequest_doesNotMatchRequestsWhoseSourcesOverlap() {
        let probe = makeRequest(startedAt: 1000, from: .probe)

        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 1000, from: .probe)))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 1000, sources: [.log, .probe])))
    }

    func test_isSameRequest_matchesOnlyWhenTheTotalsAgree() {
        let probe = makeRequest(startedAt: 1000, completedAt: 2000, total: 128, from: .probe)

        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 1010, completedAt: 2002, total: 128, from: .log)))
        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 1010, completedAt: 2002, from: .log)))
        XCTAssertTrue(makeRequest(startedAt: 1010, from: .log).isSameRequest(as: probe))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 1010, completedAt: 2002, total: 300, from: .log)))
    }

    // MARK: - Helpers

    private func makeRequest(startedAt: Double, completedAt: Double? = nil, total: Int? = nil, from source: Event.SourceKind) -> Session.Request {
        makeRequest(startedAt: startedAt, completedAt: completedAt, total: total, sources: [source])
    }

    private func makeRequest(startedAt: Double, completedAt: Double? = nil, total: Int? = nil, sources: Set<Event.SourceKind>) -> Session.Request {
        Session.Request(
            id: "r1",
            startedAt: startedAt,
            completedAt: completedAt,
            usage: total.map { Event.TokenUsage(total: $0, exactness: .exact) },
            sources: sources)
    }
}

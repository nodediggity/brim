import XCTest
import BrimCore

final class SessionRequestMatchingTests: XCTestCase {
    func test_isSameRequest_matchesAnotherSourcesRequestStartingWithinTheWindow() {
        let probe = makeRequest(startedAt: 1000, sources: [.probe])

        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 1300, sources: [.log])))
        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 700, sources: [.log])))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 1301, sources: [.log])))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 699, sources: [.log])))
    }

    func test_isSameRequest_matchesRequestsCompletingWithinTheWindowWhenTheirStartsAreFarApart() {
        let probe = makeRequest(startedAt: 1000, completedAt: 3000, sources: [.probe])

        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 2000, completedAt: 3300, sources: [.log])))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 2000, completedAt: 3301, sources: [.log])))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 2000, sources: [.log])))
    }

    func test_isSameRequest_doesNotMatchRequestsWhoseSourcesOverlap() {
        let probe = makeRequest(startedAt: 1000, sources: [.probe])

        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 1000, sources: [.probe])))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 1000, sources: [.log, .probe])))
    }

    func test_isSameRequest_matchesOnlyWhenTheTotalsAgree() {
        let probe = makeRequest(startedAt: 1000, completedAt: 2000, total: 128, sources: [.probe])

        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 1010, completedAt: 2002, total: 128, sources: [.log])))
        XCTAssertTrue(probe.isSameRequest(as: makeRequest(startedAt: 1010, completedAt: 2002, sources: [.log])))
        XCTAssertTrue(makeRequest(startedAt: 1010, sources: [.log]).isSameRequest(as: probe))
        XCTAssertFalse(probe.isSameRequest(as: makeRequest(startedAt: 1010, completedAt: 2002, total: 300, sources: [.log])))
    }

    // MARK: - Helpers

    private func makeRequest(startedAt: Double, completedAt: Double? = nil, total: Int? = nil, sources: Set<Event.SourceKind>) -> Session.Request {
        Session.Request(
            id: "r1",
            startedAt: startedAt,
            completedAt: completedAt,
            usage: total.map { Event.TokenUsage(total: $0, exactness: .exact) },
            sources: sources)
    }
}

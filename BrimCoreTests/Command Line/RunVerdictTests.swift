import BrimCore
import XCTest

final class RunVerdictTests: XCTestCase {
    func test_passesWhenEveryRequestWasMeasured() {
        XCTAssertEqual(verdict([session([exact(79, 35)])]), .passed)
    }

    func test_passesAtTheLimitAndFailsAboveIt() {
        let sessions = [session([exact(1000, 24)], contextSize: 4096)]

        XCTAssertEqual(verdict(sessions, .tokens(1024)), .passed)
        XCTAssertEqual(verdict(sessions, .tokens(1023)), .overLimit)
        XCTAssertEqual(verdict(sessions, .percent(25)), .passed)
        XCTAssertEqual(verdict(sessions, .percent(24)), .overLimit)
    }

    func test_holdsEverySessionToTheLimit() {
        XCTAssertEqual(verdict([session([exact(10, 5)]), session([exact(900, 200)])], .tokens(1000)), .overLimit)
    }

    func test_judgesTheMostTheContextHeld_notWhatItHoldsNow() {
        XCTAssertEqual(verdict([session([exact(900, 200), exact(90, 20)])], .tokens(1000)), .overLimit)
    }

    func test_aFailedRequestFailsTheRun_whereverItCame() {
        let requests = failing(makeCompletedRequests([nil, exact(79, 35)]), 1)

        XCTAssertEqual(verdict([makeMeasuredSession(tokens: 114, requests: requests)], .tokens(3000)), .requestFailed)
    }

    func test_aRunWithoutCountsIsUnmeasured() {
        XCTAssertEqual(verdict([]), .unmeasured, "Expected no sessions not to pass")
        XCTAssertEqual(verdict([session([])]), .unmeasured, "Expected no requests not to pass")
        XCTAssertEqual(verdict([session([exact(79, 35), nil])], .tokens(3000)), .unmeasured)
    }

    func test_aPercentageOfAnUnknownWindowIsUnmeasured() {
        let sessions = [session([exact(79, 35)], contextSize: nil)]

        XCTAssertEqual(verdict(sessions, .percent(75)), .unmeasured)
        XCTAssertEqual(verdict(sessions, .tokens(3000)), .passed)
    }

    func test_anOverflowFailsTheRunBeforeAnyOtherReason() {
        let requests = failing(makeCompletedRequests([exact(3000, 296), nil]), 2)

        XCTAssertEqual(verdict([makeMeasuredSession(tokens: 3296, overflow: overflow(at: 0), requests: requests)], .tokens(10)), .overflowed)
    }

    func test_aRequestStillWaitingIsNotJudged() {
        let requests = makeCompletedRequests([exact(79, 35)]) + [Session.Request(id: "open", startedAt: 50)]

        XCTAssertEqual(verdict([makeMeasuredSession(tokens: 114, requests: requests)]), .passed)
    }

    // MARK: - Helpers

    private func verdict(_ sessions: [Session], _ limit: ContextLimit? = nil) -> RunVerdict {
        RunVerdict(sessions: sessions, limit: limit)
    }

    private func session(_ usages: [Event.TokenUsage?], contextSize: Int? = 4096) -> Session {
        makeMeasuredSession(
            tokens: usages.last??.effectiveTotal, exactness: .exact, contextSize: contextSize, requests: makeCompletedRequests(usages))
    }
}

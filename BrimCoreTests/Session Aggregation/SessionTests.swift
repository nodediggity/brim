import XCTest
import BrimCore

final class SessionTests: XCTestCase {
    func test_appName_isTheProcessNameElseTheBundleIDsLastPartElseThePID() {
        XCTAssertEqual(makeSession(bundleID: "com.example.RecipeRemix", process: "Recipe Remix").appName, "Recipe Remix")
        XCTAssertEqual(makeSession(bundleID: "com.example.RecipeRemix", process: "").appName, "RecipeRemix")
        XCTAssertEqual(makeSession(bundleID: "com.example.RecipeRemix").appName, "RecipeRemix")
        XCTAssertEqual(makeSession(bundleID: "RecipeRemix").appName, "RecipeRemix")
        XCTAssertEqual(makeSession(bundleID: "").appName, "pid 100")
        XCTAssertEqual(makeSession().appName, "pid 100")
    }

    func test_appInitials_areTheFirstTwoCapitalsElseTheFirstTwoWordStartsElseTheFirstTwoCharacters() {
        XCTAssertEqual(makeSession(process: "SignalSample").appInitials, "SS")
        XCTAssertEqual(makeSession(process: "Recipe Remix").appInitials, "RR")
        XCTAssertEqual(makeSession(process: "recipe-remix").appInitials, "RR")
        XCTAssertEqual(makeSession(process: "recipe remix 2").appInitials, "RR")
        XCTAssertEqual(makeSession(process: "notes").appInitials, "NO")
        XCTAssertEqual(makeSession(process: "n").appInitials, "N")
        XCTAssertEqual(makeSession().appInitials, "P1")
    }

    func test_overflowWindowSize_isTheOverflowsOwnElseTheSessions() {
        XCTAssertNil(makeSession(contextSize: 4096).overflowWindowSize)
        XCTAssertEqual(makeSession(contextSize: 4096, overflow: Session.Overflow(timestamp: 10)).overflowWindowSize, 4096)
        XCTAssertEqual(makeSession(contextSize: 4096, overflow: Session.Overflow(contextSize: 8192, timestamp: 10)).overflowWindowSize, 8192)
    }

    func test_overflowExcess_isWhatTheRequestNeededBeyondTheWindow() {
        XCTAssertEqual(makeSession(contextSize: 4096, overflow: Session.Overflow(tokenCount: 4500, timestamp: 10)).overflowExcess, 404)
        XCTAssertNil(makeSession(contextSize: 4096, overflow: Session.Overflow(tokenCount: 4096, timestamp: 10)).overflowExcess)
        XCTAssertNil(makeSession(contextSize: 4096, overflow: Session.Overflow(timestamp: 10)).overflowExcess)
        XCTAssertNil(makeSession(overflow: Session.Overflow(tokenCount: 4500, timestamp: 10)).overflowExcess)
    }

    func test_isRespondingNow_needsARequestInFlightWithinTheIdleTimeout() {
        let waiting = makeSession(requests: [Session.Request(id: RequestID(rawValue: "r1"), startedAt: 10)])

        XCTAssertTrue(waiting.isResponding(now: 10 + SessionAggregator.idleTimeoutMs - 1))
        XCTAssertFalse(waiting.isResponding(now: 10 + SessionAggregator.idleTimeoutMs))
        XCTAssertFalse(makeSession().isResponding(now: 10))
    }

    // MARK: - Helpers

    private func makeSession(
        bundleID: String? = nil, process: String? = nil, contextSize: Int? = nil, requests: [Session.Request] = [],
        overflow: Session.Overflow? = nil
    ) -> Session {
        Session(
            key: .init(pid: 100, session: "100-1"),
            bundleID: bundleID,
            process: process,
            contextSize: contextSize,
            isImplicit: false,
            startedAt: 10,
            lastActivity: 10,
            requests: requests,
            overflow: overflow)
    }
}

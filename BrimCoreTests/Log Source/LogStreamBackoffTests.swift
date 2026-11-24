import XCTest
import BrimCore

final class LogStreamBackoffTests: XCTestCase {
    func test_delay_doublesFromOneSecondUpTo30() {
        let delays = (1...8).map(LogStreamBackoff.delay(attempt:))

        XCTAssertEqual(delays, [.seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(16), .seconds(30), .seconds(30), .seconds(30)])
    }

    func test_delay_staysAt30ForAnyLaterAttempt() {
        XCTAssertEqual(LogStreamBackoff.delay(attempt: 1_000), .seconds(30))
        XCTAssertEqual(LogStreamBackoff.delay(attempt: .max), .seconds(30))
    }

    func test_delay_isOneSecondForAnAttemptBelowOne() {
        XCTAssertEqual(LogStreamBackoff.delay(attempt: 0), .seconds(1))
        XCTAssertEqual(LogStreamBackoff.delay(attempt: -3), .seconds(1))
    }

    func test_attempt_countsUpWhileRunsAreShort() {
        XCTAssertEqual(LogStreamBackoff.attempt(after: 0, ran: .zero), 1)
        XCTAssertEqual(LogStreamBackoff.attempt(after: 1, ran: .seconds(3)), 2)
        XCTAssertEqual(LogStreamBackoff.attempt(after: 5, ran: .milliseconds(9_999)), 6)
    }

    func test_attempt_startsAgainAfterARunOf10SecondsOrMore() {
        XCTAssertEqual(LogStreamBackoff.attempt(after: 5, ran: .seconds(10)), 1)
        XCTAssertEqual(LogStreamBackoff.attempt(after: 5, ran: .seconds(3_600)), 1)
    }

    func test_attempt_doesNotOverflow() {
        XCTAssertEqual(LogStreamBackoff.attempt(after: .max, ran: .zero), .max)
    }
}

import BrimCore
import XCTest

final class SourceHealthTests: XCTestCase {
    func test_needsAttention_whileReconnectingDegradedOrFailed() {
        let problem = SourceHealth.Problem.logFormatNotUnderstood
        let healths: [(SourceHealth, Bool)] = [
            (.idle, false), (.running, false), (.finished, false),
            (.reconnecting(attempt: 1), true), (.degraded(problem), true), (.failed(problem), true),
        ]

        for (health, expected) in healths {
            XCTAssertEqual(health.needsAttention, expected, "\(health)")
        }
    }
}

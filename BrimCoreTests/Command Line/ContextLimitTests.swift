import BrimCore
import XCTest

final class ContextLimitTests: XCTestCase {
    func test_init_readsTokensAndPercentages() {
        for (text, limit) in [
            ("1", ContextLimit.tokens(1)), ("3000", .tokens(3000)), ("1%", .percent(1)), ("75%", .percent(75)), ("100%", .percent(100)),
        ] {
            XCTAssertEqual(ContextLimit(text), limit, text)
            XCTAssertEqual(limit.description, text)
        }
    }

    func test_init_refusesAnythingElse() {
        for text in ["", "%", "0", "0%", "-1", "101%", "7.5%", "3,000", "75 %", "many", "99999999999999999999"] {
            XCTAssertNil(ContextLimit(text), text)
        }
    }
}

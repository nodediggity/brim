import XCTest
import BrimCore

final class ContextBudgetTests: XCTestCase {
    func test_fill_isTheTokensOverTheContextSizeAndIsNotCapped() {
        XCTAssertEqual(ContextBudget.fill(tokens: 3000, contextSize: 4096), 3000.0 / 4096)
        XCTAssertEqual(ContextBudget.fill(tokens: 0, contextSize: 4096), 0)
        XCTAssertEqual(ContextBudget.fill(tokens: 4096, contextSize: 4096), 1)
        XCTAssertEqual(ContextBudget.fill(tokens: 6144, contextSize: 4096), 1.5)
    }

    func test_fill_isUnknownWithoutTokensOrAPositiveContextSize() {
        XCTAssertNil(ContextBudget.fill(tokens: nil, contextSize: 4096))
        XCTAssertNil(ContextBudget.fill(tokens: 100, contextSize: nil))
        XCTAssertNil(ContextBudget.fill(tokens: 100, contextSize: 0))
        XCTAssertNil(ContextBudget.fill(tokens: 100, contextSize: -1))
    }
}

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

    func test_default_warnsFromSixtyPercentAndIsCriticalFromEightyFive() {
        XCTAssertEqual(ContextBudget.default.warningThreshold, 0.60)
        XCTAssertEqual(ContextBudget.default.criticalThreshold, 0.85)
    }

    func test_init_keepsAPairWithWarningAboveZeroBelowCriticalAndCriticalAtMostOne() {
        let budget = ContextBudget(warning: 0.5, critical: 0.75)
        XCTAssertEqual(budget?.warningThreshold, 0.5)
        XCTAssertEqual(budget?.criticalThreshold, 0.75)

        XCTAssertEqual(ContextBudget(warning: 0.5, critical: 1.0)?.criticalThreshold, 1.0)
    }

    func test_init_rejectsAnyOtherPair() {
        let rejected: [(warning: Double, critical: Double)] = [(0.0, 0.5), (0.6, 0.6), (0.9, 0.8), (0.5, 1.01), (-0.1, 0.5)]

        for pair in rejected {
            XCTAssertNil(ContextBudget(warning: pair.warning, critical: pair.critical), "\(pair)")
        }
    }
}

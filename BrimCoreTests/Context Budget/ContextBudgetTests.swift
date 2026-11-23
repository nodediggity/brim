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

    func test_level_aroundTheDefaultBoundariesOfA4096TokenWindow() {
        let cases: [(tokens: Int, level: ContextBudget.Level)] = [
            (0, .ok), (2457, .ok), (2458, .warning), (3481, .warning), (3482, .critical), (4096, .critical), (4097, .exceeded),
        ]

        for (tokens, level) in cases {
            XCTAssertEqual(ContextBudget.default.level(tokens: tokens, contextSize: 4096), level, "\(tokens)")
        }
    }

    func test_level_isTheHigherLevelExactlyAtAThreshold() {
        XCTAssertEqual(ContextBudget.default.level(tokens: 59, contextSize: 100), .ok)
        XCTAssertEqual(ContextBudget.default.level(tokens: 60, contextSize: 100), .warning)
        XCTAssertEqual(ContextBudget.default.level(tokens: 84, contextSize: 100), .warning)
        XCTAssertEqual(ContextBudget.default.level(tokens: 85, contextSize: 100), .critical)
    }

    func test_level_usesTheBudgetsThresholds() {
        let budget = ContextBudget(warning: 0.5, critical: 0.75)!

        XCTAssertEqual(budget.level(tokens: 49, contextSize: 100), .ok)
        XCTAssertEqual(budget.level(tokens: 50, contextSize: 100), .warning)
        XCTAssertEqual(budget.level(tokens: 74, contextSize: 100), .warning)
        XCTAssertEqual(budget.level(tokens: 75, contextSize: 100), .critical)
    }

    func test_level_isUnknownWithoutAFill() {
        XCTAssertEqual(ContextBudget.default.level(tokens: nil, contextSize: 4096), .unknown)
        XCTAssertEqual(ContextBudget.default.level(tokens: 100, contextSize: nil), .unknown)
        XCTAssertEqual(ContextBudget.default.level(tokens: 100, contextSize: 0), .unknown)
    }

    func test_level_isExceededOnceTheContextOverflowedWhateverTheNumbers() {
        XCTAssertEqual(ContextBudget.default.level(tokens: 10, contextSize: 4096, overflowed: true), .exceeded)
        XCTAssertEqual(ContextBudget.default.level(tokens: nil, contextSize: nil, overflowed: true), .exceeded)
    }

    func test_sessionFillAndLevel_comeFromItsContextTokensAndContextSize() {
        let session = makeSession(contextTokens: 3000, contextSize: 4096)

        XCTAssertEqual(ContextBudget.fill(for: session), 3000.0 / 4096)
        XCTAssertEqual(ContextBudget.default.level(for: session), .warning)
    }

    func test_sessionLevel_isExceededOnceTheSessionOverflowed() {
        let session = makeSession(contextTokens: 10, contextSize: 4096, overflow: Session.Overflow(timestamp: 1))

        XCTAssertEqual(ContextBudget.default.level(for: session), .exceeded)
    }

    func test_sessionFillAndLevel_areUnknownWithoutAMeasurement() {
        let session = makeSession(contextTokens: nil, contextSize: 4096)

        XCTAssertNil(ContextBudget.fill(for: session))
        XCTAssertEqual(ContextBudget.default.level(for: session), .unknown)
    }

    func test_levels_areOrderedFromTheLeastToTheMostSevere() {
        let levels: [ContextBudget.Level] = [.critical, .unknown, .exceeded, .ok, .warning]

        XCTAssertEqual(levels.sorted(), [.unknown, .ok, .warning, .critical, .exceeded])
    }

    func test_init_rejectsAnyOtherPair() {
        let rejected: [(warning: Double, critical: Double)] = [(0.0, 0.5), (0.6, 0.6), (0.9, 0.8), (0.5, 1.01), (-0.1, 0.5)]

        for pair in rejected {
            XCTAssertNil(ContextBudget(warning: pair.warning, critical: pair.critical), "\(pair)")
        }
    }

    // MARK: - Helpers

    private func makeSession(contextTokens: Int?, contextSize: Int?, overflow: Session.Overflow? = nil) -> Session {
        Session(
            key: Session.Key(pid: 100, session: "100-1"),
            contextSize: contextSize,
            isImplicit: false,
            startedAt: 0,
            lastActivity: 0,
            context: contextTokens.map { Session.Context(tokens: $0, exactness: .exact, basis: .request, timestamp: 0) },
            overflow: overflow)
    }
}

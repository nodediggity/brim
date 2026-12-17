import BrimCore
import XCTest

final class SessionComparisonTests: XCTestCase {
    func test_rows_alignTheRunsByRequest() {
        let sut = makeSUT(a: tripPlanner, b: runB)

        XCTAssertEqual(sut.rows.map(\.number), [1, 2, 3, 4, 5])
        XCTAssertEqual(sut.rows.map(\.inputA), [1121, 1355, 1610, 1872, 2476].map { tokens($0) })
        XCTAssertEqual(sut.rows.map(\.inputB), [1121, 1014, 1269, 1531, 2135].map { tokens($0) })
        XCTAssertEqual(sut.rows.map(\.delta), [0, -341, -341, -341, -341].map { tokens($0) })
        XCTAssertEqual(sut.comparedRequests, 5)
    }

    func test_rows_runToTheLongerRun() {
        let sut = makeSUT(a: tripPlanner, b: Array(runB.prefix(3)))

        XCTAssertEqual(sut.rows.map(\.number), [1, 2, 3, 4, 5])
        XCTAssertEqual(sut.rows.map(\.inputA), [1121, 1355, 1610, 1872, 2476].map { tokens($0) })
        XCTAssertEqual(sut.rows.map(\.inputB), [tokens(1121), tokens(1014), tokens(1269), nil, nil])
        XCTAssertEqual(sut.rows.map(\.delta), [tokens(0), tokens(-341), tokens(-341), nil, nil])
        XCTAssertEqual(sut.comparedRequests, 3)
    }

    func test_rows_countOnlyMeasuredRequests() {
        let sut = makeSUT(
            a: [exact(100, 20), nil, Event.TokenUsage(input: 125, exactness: .exact), exact(130, 10)],
            b: [exact(100, 20), exact(120, 10)])

        XCTAssertEqual(sut.rows.map(\.number), [1, 2])
        XCTAssertEqual(sut.rows.map(\.inputA), [tokens(100), tokens(130)])
        XCTAssertEqual(sut.rows.map(\.delta), [tokens(0), tokens(-10)])
        XCTAssertEqual(sut.comparedRequests, 2)
    }

    func test_rows_giveNoInputForATotalWithoutOne() {
        let sut = makeSUT(a: [total(120)], b: [exact(100, 20)])

        XCTAssertEqual(sut.rows.map(\.inputA), [nil])
        XCTAssertEqual(sut.rows.map(\.inputB), [tokens(100)])
        XCTAssertEqual(sut.rows.map(\.delta), [nil])
    }

    func test_rows_carryEachInputsExactness() {
        let sut = makeSUT(
            a: [Event.TokenUsage(input: 100, output: 20, total: 120, exactness: .estimated), exact(130, 10)],
            b: [exact(110, 20), Event.TokenUsage(input: 120, output: 10, total: 130, exactness: .counted)])

        XCTAssertEqual(sut.rows.map(\.inputA), [tokens(100, .estimated), tokens(130)])
        XCTAssertEqual(sut.rows.map(\.inputB), [tokens(110), tokens(120, .counted)])
        XCTAssertEqual(sut.rows.map(\.delta), [tokens(10, .estimated), tokens(-10, .counted)])
    }

    func test_sides_compareTheContextAfterTheLastRequest() {
        let sut = makeSUT(a: tripPlanner, b: runB)

        XCTAssertEqual(sut.a.context, tokens(2618))
        XCTAssertEqual(sut.b.context, tokens(2277))
        XCTAssertEqual(sut.a.contextSize, 4096)
        XCTAssertEqual(sut.a.fill, 2618.0 / 4096)
        XCTAssertEqual(sut.b.fill, 2277.0 / 4096)
        XCTAssertEqual(sut.a.level, .warning)
        XCTAssertEqual(sut.b.level, .ok)
        XCTAssertEqual(sut.a.requests, 5)
        XCTAssertEqual(sut.difference, tokens(-341))
        XCTAssertEqual(sut.relativeDifference ?? 0, -341.0 / 2618, accuracy: 0.000_001)
    }

    func test_sides_compareAtTheShorterRunsLength() {
        let sut = makeSUT(a: tripPlanner, b: Array(runB.prefix(3)))

        XCTAssertEqual(sut.a.context, tokens(1798))
        XCTAssertEqual(sut.b.context, tokens(1457))
        XCTAssertEqual(sut.a.requests, 5)
        XCTAssertEqual(sut.b.requests, 3)
        XCTAssertEqual(sut.difference, tokens(-341))
    }

    func test_sides_countEveryRequestOfTheSession() {
        let sut = makeSUT(a: [exact(100, 20), nil, Event.TokenUsage(input: 125, exactness: .exact)], b: [exact(100, 20)])

        XCTAssertEqual(sut.a.requests, 3)
        XCTAssertEqual(sut.b.requests, 1)
    }

    func test_difference_isAsExactAsTheLessExactContext() {
        let sut = makeSUT(a: [Event.TokenUsage(input: 100, output: 20, total: 120, exactness: .estimated)], b: [exact(110, 20)])

        XCTAssertEqual(sut.a.context, tokens(120, .estimated))
        XCTAssertEqual(sut.difference, tokens(10, .estimated))
    }

    func test_sides_withNoRequestComparedTakeTheSessionsNewestMeasurement() {
        let sut = makeSUT(
            a: makeMeasuredSession(tokens: 900, exactness: .counted),
            b: makeMeasuredSession(tokens: 1200, exactness: .estimated, requests: makeCompletedRequests(runB)))

        XCTAssertEqual(sut.comparedRequests, 0)
        XCTAssertEqual(sut.a.context, tokens(900, .counted))
        XCTAssertEqual(sut.b.context, tokens(1200, .estimated))
        XCTAssertEqual(sut.difference, tokens(300, .estimated))
    }

    func test_sides_withNoRequestComparedCountTheWholeRunsOverflow() {
        let overflowed = makeMeasuredSession(
            tokens: 1798, exactness: .exact, overflow: overflow(at: 100), requests: makeCompletedRequests(Array(tripPlanner.prefix(3))))

        let sut = makeSUT(a: overflowed, b: makeMeasuredSession(tokens: 900))

        XCTAssertTrue(sut.a.overflowed)
        XCTAssertEqual(sut.a.level, .exceeded)
        XCTAssertNil(sut.a.turnsLeft)
    }

    func test_relativeDifference_needsAContextAboveZero() {
        let sut = makeSUT(a: [exact(0, 0)], b: [exact(10, 5)])

        XCTAssertEqual(sut.difference, tokens(15))
        XCTAssertNil(sut.relativeDifference)
    }

    func test_sides_giveTheLatestFailedRequestOnlyWhenTheWholeRunIsCompared() {
        let failed = makeMeasuredSession(tokens: nil, requests: failing(makeCompletedRequests(tripPlanner + [nil]), 6))

        XCTAssertEqual(makeSUT(a: failed, b: run(runB)).a.failedRequest, 6)
        XCTAssertNil(makeSUT(a: failed, b: run(Array(runB.prefix(3)))).a.failedRequest)
        XCTAssertNil(makeSUT(a: run(tripPlanner), b: run(runB)).a.failedRequest)
    }

    func test_sides_overflowOnlyWhenTheWholeRunIsCompared() {
        let whole = makeSUT(a: overflowed(tripPlanner), b: run(runB))
        let part = makeSUT(a: overflowed(tripPlanner), b: run(Array(runB.prefix(3))))

        XCTAssertTrue(whole.a.overflowed)
        XCTAssertEqual(whole.a.level, .exceeded)
        XCTAssertNil(whole.a.turnsLeft)
        XCTAssertFalse(part.a.overflowed)
        XCTAssertEqual(part.a.level, .ok)
        XCTAssertEqual(part.a.turnsLeft, 8)
    }

    func test_turnsLeft_useTheAverageGrowthUpToTheComparedRequest() {
        let whole = makeSUT(a: tripPlanner, b: runB)
        let part = makeSUT(a: tripPlanner, b: Array(runB.prefix(3)))

        XCTAssertEqual(whole.a.turnsLeft, 4)
        XCTAssertEqual(whole.b.turnsLeft, 7)
        XCTAssertEqual(part.a.turnsLeft, 8)
        XCTAssertEqual(part.b.turnsLeft, 29)
    }

    func test_turnsLeft_needAPositiveAverage() {
        let one = makeSUT(a: [exact(100, 20)], b: [exact(100, 20)])
        let shrinking = makeSUT(a: [exact(100, 20), exact(80, 10)], b: [exact(100, 20), exact(100, 20)])

        XCTAssertNil(one.a.turnsLeft)
        XCTAssertNil(shrinking.a.turnsLeft)
        XCTAssertNil(shrinking.b.turnsLeft)
    }

    func test_partChanges_compareASetupPartEitherRunHas() {
        let sut = makeSUT(a: run(tripPlanner, outputFormat: 341, setupMeasured: true), b: run(runB, setupMeasured: true))

        XCTAssertEqual(sut.partChanges.map(\.part), [.outputFormat])
        XCTAssertEqual(sut.partChanges.map(\.a), [tokens(341, .counted)])
        XCTAssertEqual(sut.partChanges.map(\.b), [tokens(0, .counted)])
        XCTAssertEqual(sut.partChanges.map(\.delta), [tokens(-341, .counted)])
    }

    func test_partChanges_leaveAPartNotMeasuredWhenItsRunsSetupIsNot() {
        let sut = makeSUT(a: run(tripPlanner, instructions: 412), b: run(runB))

        XCTAssertEqual(sut.partChanges.map(\.a), [tokens(412, .counted)])
        XCTAssertEqual(sut.partChanges.map(\.b), [nil])
        XCTAssertEqual(sut.partChanges.map(\.delta), [tokens(-412, .counted)])
    }

    func test_partChanges_followTheSetupOrder() {
        let sut = makeSUT(
            a: run(tripPlanner, instructions: 400, toolDefinitions: 200, setupMeasured: true),
            b: run(runB, outputFormat: 50, setupMeasured: true))

        XCTAssertEqual(sut.partChanges.map(\.part), [.instructions, .toolDefinitions, .outputFormat])
        XCTAssertEqual(sut.partChanges.map(\.a), [400, 200, 0].map { tokens($0, .counted) })
        XCTAssertEqual(sut.partChanges.map(\.b), [0, 0, 50].map { tokens($0, .counted) })
    }

    func test_partChanges_skipAPartNeitherRunHas() {
        let sut = makeSUT(a: run(tripPlanner, setupMeasured: true), b: run(runB, setupMeasured: true))

        XCTAssertEqual(sut.partChanges, [])
    }

    func test_steadyChange_startsWhereTheEqualDeltasToTheLastRequestStart() {
        let whole = makeSUT(a: tripPlanner, b: runB)
        let part = makeSUT(a: tripPlanner, b: Array(runB.prefix(3)))

        XCTAssertEqual(whole.steadyChange?.from, 2)
        XCTAssertEqual(whole.steadyChange?.perRequest, tokens(-341))
        XCTAssertEqual(part.steadyChange?.from, 2)
    }

    func test_steadyChange_fromTheFirstRequestIsAsExactAsItsLeastExactDelta() {
        let sut = makeSUT(
            a: [exact(100, 20), exact(130, 10)],
            b: [exact(110, 20), Event.TokenUsage(input: 140, output: 10, total: 150, exactness: .estimated)])

        XCTAssertEqual(sut.steadyChange?.from, 1)
        XCTAssertEqual(sut.steadyChange?.perRequest, tokens(10, .estimated))
    }

    func test_steadyChange_needsTwoEqualDeltasEndingInAKnownNonZeroOne() {
        XCTAssertNil(makeSUT(a: tripPlanner, b: varying).steadyChange)
        XCTAssertNil(makeSUT(a: tripPlanner, b: tripPlanner).steadyChange)
        XCTAssertNil(makeSUT(a: [exact(100, 20)], b: [exact(110, 20)]).steadyChange)
        XCTAssertNil(
            makeSUT(
                a: [exact(100, 20), exact(130, 10), exact(150, 10)],
                b: [exact(110, 20), exact(140, 10), total(170)]
            ).steadyChange)
    }

    func test_banner_needsAContextOnEachSide() {
        let sut = makeSUT(a: [], b: runB)

        XCTAssertNil(sut.banner)
    }

    func test_banner_isNoneWithNoRequestCompared() {
        let sut = makeSUT(a: makeMeasuredSession(tokens: 900), b: makeMeasuredSession(tokens: 1200))

        XCTAssertNil(sut.banner)
        XCTAssertEqual(SessionComparisonPresenter.summary(of: sut, locale: english), "Not enough requests with token counts to compare yet.")
    }

    func test_banner_statesASteadyChange() {
        let sut = makeSUT(a: tripPlanner, b: runB)

        XCTAssertEqual(sut.banner?.statement, .steadyChange(.init(from: 2, perRequest: tokens(-341)), a: tokens(2618), b: tokens(2277)))
    }

    func test_banner_statesTheContextsWhenTheTotalsGoAgainstTheSteadyChange() {
        let longer = makeSUT(
            a: [exact(100, 20), exact(130, 10), exact(150, 10)],
            b: [exact(90, 20), exact(120, 10), exact(140, 100)])
        let level = makeSUT(
            a: [exact(100, 20), exact(130, 10), exact(150, 10)],
            b: [exact(90, 20), exact(120, 10), exact(140, 20)])

        XCTAssertEqual(longer.steadyChange?.perRequest, tokens(-10))
        XCTAssertEqual(longer.banner?.statement, .different(a: tokens(160), b: tokens(240), after: 3))
        XCTAssertEqual(level.banner?.statement, .same(tokens(160), after: 3))
    }

    func test_banner_statesTheContextsWithoutASteadyChange() {
        let estimated = Event.TokenUsage(input: 2476, output: 142, total: 2618, exactness: .estimated)

        XCTAssertEqual(makeSUT(a: tripPlanner, b: varying).banner?.statement, .different(a: tokens(2618), b: tokens(2542), after: 5))
        XCTAssertEqual(makeSUT(a: tripPlanner, b: tripPlanner).banner?.statement, .same(tokens(2618), after: 5))
        XCTAssertEqual(makeSUT(a: [estimated], b: [exact(2476, 142)]).banner?.statement, .same(tokens(2618, .estimated), after: 1))
    }

    func test_banner_namesTheLevelRunBStaysBelowOrCrosses() {
        let critical = [exact(3500, 100)]
        let ok = [exact(2200, 77)]

        XCTAssertEqual(makeSUT(a: tripPlanner, b: runB).banner?.clause, .staysBelow(.warning))
        XCTAssertEqual(makeSUT(a: runB, b: tripPlanner).banner?.clause, .crosses(.warning))
        XCTAssertEqual(makeSUT(a: critical, b: ok).banner?.clause, .staysBelow(.critical))
        XCTAssertEqual(makeSUT(a: ok, b: critical).banner?.clause, .crosses(.critical))
        XCTAssertEqual(makeSUT(a: [exact(4200, 10)], b: [exact(2476, 142)]).banner?.clause, .staysBelow(.critical))
    }

    func test_banner_hasNoClauseForEqualLevels() {
        let sut = makeSUT(a: tripPlanner, b: varying)

        XCTAssertNotNil(sut.banner)
        XCTAssertNil(sut.banner?.clause)
    }

    func test_banner_hasNoLevelClauseWhenALevelIsUnknown() {
        let unsized = makeMeasuredSession(tokens: nil, contextSize: nil, requests: makeCompletedRequests(tripPlanner))

        let unknownA = makeSUT(a: unsized, b: run(runB))
        let unknownB = makeSUT(a: run(runB), b: unsized)

        XCTAssertEqual(unknownA.a.level, .unknown)
        XCTAssertNotNil(unknownA.banner)
        XCTAssertNil(unknownA.banner?.clause)
        XCTAssertNotNil(unknownB.banner)
        XCTAssertNil(unknownB.banner?.clause)
    }

    func test_banner_saysWhichRunRanOutOfContext() {
        let overflowedA = overflowed(tripPlanner)
        let overflowedB = overflowed(runB)

        XCTAssertEqual(makeSUT(a: overflowedA, b: run(runB)).banner?.clause, .doesNotRunOut)
        XCTAssertEqual(makeSUT(a: run(tripPlanner), b: overflowedB).banner?.clause, .runsOutWhereADidNot)
        let both = makeSUT(a: overflowedA, b: overflowedB)
        XCTAssertNotNil(both.banner)
        XCTAssertNil(both.banner?.clause)
    }

    func test_banner_ignoresAnOverflowPastTheComparedRequest() {
        let sut = makeSUT(a: overflowed(tripPlanner), b: run(Array(runB.prefix(3))))

        XCTAssertNotNil(sut.banner)
        XCTAssertNil(sut.banner?.clause)
    }

    func test_banner_namesTheLargestPartChange() {
        let sut = makeSUT(
            a: run(tripPlanner, instructions: 400, toolDefinitions: 200, setupMeasured: true),
            b: run(runB, outputFormat: 50, setupMeasured: true))

        XCTAssertEqual(sut.banner?.partChange?.part, .instructions)
        XCTAssertEqual(sut.banner?.partChange?.delta, tokens(-400, .counted))
    }

    func test_banner_namesTheFirstPartOnATie() {
        let sut = makeSUT(
            a: run(tripPlanner, instructions: 100, setupMeasured: true),
            b: run(runB, toolDefinitions: 100, setupMeasured: true))

        XCTAssertEqual(sut.banner?.partChange?.part, .instructions)
    }

    func test_banner_namesNoPartWhenNoneChanged() {
        let sut = makeSUT(a: run(tripPlanner, instructions: 400), b: run(runB, instructions: 400))

        XCTAssertNotNil(sut.banner)
        XCTAssertNil(sut.banner?.partChange)
    }

    func test_summary_saysWhatTheDesignShows() {
        let sut = makeSUT(a: run(tripPlanner, outputFormat: 341, setupMeasured: true), b: run(runB, setupMeasured: true))

        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: sut, locale: english),
            "From request 2 on, each compared request in run B reads 341 fewer input tokens, so it ends at 2,277 instead of 2,618. "
                + "Run B stays below the warning level. Output format changed by -341 tokens (341 \u{2192} 0).")
    }

    func test_summary_givesBothContextsWithoutASteadyChange() {
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: tripPlanner, b: varying), locale: english),
            "Run B uses 2,542 tokens after 5 requests, against 2,618 for run A.")
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: [exact(100, 20)], b: [exact(110, 20)]), locale: english),
            "Run B uses 130 tokens after 1 request, against 120 for run A.")
    }

    func test_summary_saysWhenBothRunsUseTheSame() {
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: tripPlanner, b: tripPlanner), locale: english),
            "Both runs use 2,618 tokens after 5 requests.")
    }

    func test_summary_saysWhenEveryRequestDiffers() {
        let sut = makeSUT(a: [exact(100, 20), exact(130, 10)], b: [exact(110, 20), exact(140, 10)])

        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: sut, locale: english),
            "Every compared request in run B reads 10 more input tokens, so it ends at 150 instead of 140.")
    }

    func test_summary_saysWhichLevelRunBCrossesAndWhichRunRanOut() {
        let overflowedPlanner = overflowed(tripPlanner)

        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: runB, b: tripPlanner), locale: english),
            "From request 2 on, each compared request in run B reads 341 more input tokens, so it ends at 2,618 instead of 2,277. "
                + "Run B crosses the warning level.")
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: overflowedPlanner, b: run(runB)), locale: english),
            "From request 2 on, each compared request in run B reads 341 fewer input tokens, so it ends at 2,277 instead of 2,618. "
                + "Run B doesn't run out of context.")
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: run(runB), b: overflowedPlanner), locale: english),
            "From request 2 on, each compared request in run B reads 341 more input tokens, so it ends at 2,618 instead of 2,277. "
                + "Run B runs out of context where run A didn't.")
    }

    func test_summary_namesTheCriticalLevel() {
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: [exact(3500, 100)], b: [exact(2200, 77)]), locale: english),
            "Run B uses 2,277 tokens after 1 request, against 3,600 for run A. Run B stays below the critical level.")
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: [exact(2200, 77)], b: [exact(3500, 100)]), locale: english),
            "Run B uses 3,600 tokens after 1 request, against 2,277 for run A. Run B crosses the critical level.")
    }

    func test_summary_namesThePartWithItsSignAndUnmeasuredValues() {
        let grew = makeSUT(a: run(tripPlanner, instructions: 400), b: run(tripPlanner, instructions: 450))
        let new = makeSUT(a: run(tripPlanner), b: run(tripPlanner, toolDefinitions: 50))
        let gone = makeSUT(a: run(tripPlanner, outputFormat: 30), b: run(tripPlanner))

        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: grew, locale: english),
            "Both runs use 2,618 tokens after 5 requests. Instructions changed by +50 tokens (400 \u{2192} 450).")
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: new, locale: english),
            "Both runs use 2,618 tokens after 5 requests. Tool descriptions changed by +50 tokens (not measured \u{2192} 50).")
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: gone, locale: english),
            "Both runs use 2,618 tokens after 5 requests. Output format changed by -30 tokens (30 \u{2192} not measured).")
    }

    func test_summary_saysWhenThereIsNotEnoughToCompare() {
        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: makeSUT(a: [], b: runB), locale: english), "Not enough requests with token counts to compare yet.")
    }

    func test_summary_formatsNumbersForTheLocale() {
        let sut = makeSUT(a: run(tripPlanner, instructions: 1400), b: run(tripPlanner, instructions: 2450))

        XCTAssertEqual(
            SessionComparisonPresenter.summary(of: sut, locale: Locale(identifier: "de_DE")),
            "Both runs use 2.618 tokens after 5 requests. Instructions changed by +1.050 tokens (1.400 \u{2192} 2.450).")
    }

    func test_hugeCounts_giveDeltasAndADifferenceWithoutTrapping() {
        let sut = makeSUT(a: [exact(Int.max, 0)], b: [exact(0, 0)])

        XCTAssertEqual(sut.rows.map(\.delta), [tokens(-Int.max)])
        XCTAssertEqual(sut.difference, tokens(-Int.max))
        XCTAssertEqual(sut.relativeDifference, -1)
    }

    func test_turnsLeft_isNoneWhenTooLargeForAnInteger() {
        let session = makeMeasuredSession(tokens: nil, contextSize: Int.max, requests: makeCompletedRequests([exact(0, 0), exact(0, 1)]))

        let sut = makeSUT(a: session, b: session)

        XCTAssertNil(sut.a.turnsLeft)
    }

    // MARK: - Helpers

    private let english = Locale(identifier: "en_US")

    /// Inputs that differ from the trip planner's by varying amounts, so no delta repeats to the end.
    private let varying = [exact(1121, 156), exact(1300, 171), exact(1610, 188), exact(1800, 214), exact(2400, 142)]

    /// The trip planner without the output format from request 2 on: 341 fewer input tokens each.
    private let runB = [exact(1121, 156), exact(1014, 171), exact(1269, 188), exact(1531, 214), exact(2135, 142)]

    private func makeSUT(a: [Event.TokenUsage?], b: [Event.TokenUsage?]) -> SessionComparison {
        makeSUT(a: run(a), b: run(b))
    }

    private func makeSUT(a: Session, b: Session) -> SessionComparison {
        SessionComparison(a: a, b: b, budget: .default)
    }

    private func run(
        _ usages: [Event.TokenUsage?],
        instructions: Int? = nil,
        toolDefinitions: Int? = nil,
        outputFormat: Int? = nil,
        setupMeasured: Bool = false
    ) -> Session {
        makeMeasuredSession(
            tokens: nil, requests: makeCompletedRequests(usages), instructions: instructions,
            toolDefinitions: toolDefinitions, outputFormat: outputFormat, setupMeasured: setupMeasured)
    }

    /// A run of `usages` as completed requests that overflows after them.
    private func overflowed(_ usages: [Event.TokenUsage?]) -> Session {
        makeMeasuredSession(tokens: nil, overflow: overflow(at: 100), requests: makeCompletedRequests(usages))
    }
}

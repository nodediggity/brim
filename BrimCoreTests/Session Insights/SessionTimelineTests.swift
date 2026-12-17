import BrimCore
import XCTest

final class SessionTimelineTests: XCTestCase {
    func test_bars_holdEachRequestsContextAsInTheTripPlanner() {
        let sut = makeSUT(tripPlanner, instructions: 412)

        XCTAssertEqual(sut.bars.map(\.number), [1, 2, 3, 4, 5])
        XCTAssertEqual(sut.bars.map(\.total), [1277, 1526, 1798, 2086, 2618])
        XCTAssertEqual(
            sut.bars.last?.shares,
            [
                share(.instructions, 412, .counted),
                share(.earlierTurns, 2064),
                share(.latestResponse, 142),
            ])
    }

    func test_bars_splitOutEachMeasuredSetupPart() {
        let sut = makeSUT(tripPlanner, instructions: 412, toolDefinitions: 286, outputFormat: 341)

        XCTAssertEqual(
            sut.bars.last?.shares,
            [
                share(.instructions, 412, .counted),
                share(.toolDefinitions, 286, .counted),
                share(.outputFormat, 341, .counted),
                share(.earlierTurns, 1437),
                share(.latestResponse, 142),
            ])
    }

    func test_bars_capEachSetupPartByTheRoomLeft() {
        let sut = makeSUT([exact(100, 20)], instructions: 90, toolDefinitions: 50, outputFormat: 30)

        XCTAssertEqual(
            sut.bars.map(\.shares),
            [
                [
                    share(.instructions, 90, .counted),
                    share(.toolDefinitions, 10, .counted),
                    share(.earlierTurns, 0),
                    share(.latestResponse, 20),
                ]
            ])
        XCTAssertEqual(sut.bars.map(\.total), [120])
    }

    func test_bars_takeTheRequestsExactness() {
        let sut = makeSUT([Event.TokenUsage(input: 100, output: 20, total: 120, exactness: .estimated)], instructions: 40)

        XCTAssertEqual(
            sut.bars.map(\.shares),
            [
                [
                    share(.instructions, 40, .counted),
                    share(.earlierTurns, 60, .estimated),
                    share(.latestResponse, 20, .estimated),
                ]
            ])
    }

    func test_bars_skipRequestsInFlightOrWithoutATotal() {
        var requests = makeCompletedRequests([exact(100, 20), nil, Event.TokenUsage(input: 125, exactness: .exact), exact(130, 10)])
        requests.append(Session.Request(id: "r5", startedAt: 50, usage: exact(150, 10)))

        let sut = makeSUT(requests: requests)

        XCTAssertEqual(sut.bars.map(\.number), [1, 4])
        XCTAssertEqual(sut.bars.map(\.total), [120, 140])
    }

    func test_bars_takeNoMoreResponseThanTheTotal() {
        let sut = makeSUT([Event.TokenUsage(output: 50, total: 30, exactness: .exact)])

        XCTAssertEqual(sut.bars.map(\.shares), [[share(.earlierTurns, 0), share(.latestResponse, 30)]])
    }

    func test_turns_followTheConversationAsInTheTripPlanner() {
        let sut = makeSUT(tripPlanner, instructions: 412)

        XCTAssertEqual(sut.turns.map(\.number), [1, 2, 3, 4, 5])
        XCTAssertEqual(sut.turns.map(\.prompt), [709, 78, 84, 74, 390])
        XCTAssertEqual(sut.turns.map(\.response), [156, 171, 188, 214, 142])
        XCTAssertEqual(sut.turns.map(\.includesSetup), [true, false, false, false, false])
        XCTAssertEqual(sut.turns.map(\.exactness), [.exact, .exact, .exact, .exact, .exact])
    }

    func test_firstTurn_takesOutTheMeasuredSetup() {
        let sut = makeSUT(tripPlanner, instructions: 412, toolDefinitions: 286, outputFormat: 341, setupMeasured: true)

        XCTAssertEqual(sut.turns.first?.prompt, 82)
        XCTAssertEqual(sut.turns.first?.includesSetup, false)
    }

    func test_firstTurn_takesOutNoMoreSetupThanItsInput() {
        let sut = makeSUT([exact(100, 20)], instructions: 90, toolDefinitions: 50, setupMeasured: true)

        XCTAssertEqual(sut.turns.map(\.prompt), [0])
    }

    func test_turns_includeFailedRequestsButNotRequestsInFlight() {
        var requests = makeCompletedRequests([exact(100, 20), nil, exact(130, 10)])
        requests.append(Session.Request(id: "r4", startedAt: 40))

        let sut = makeSUT(requests: requests)

        XCTAssertEqual(sut.turns.map(\.number), [1, 2, 3])
        XCTAssertEqual(sut.turns.map(\.prompt), [100, nil, 10])
        XCTAssertEqual(sut.turns.map(\.response), [20, nil, 10])
        XCTAssertEqual(sut.turns.map(\.exactness), [.exact, nil, .exact])
    }

    func test_turns_markOnlyTheRequestThatRanOutOfContext() {
        let sut = makeSUT([exact(100, 20), nil, exact(130, 10), nil], overflow: overflow(at: 45))

        XCTAssertEqual(sut.turns.map(\.ranOutOfContext), [false, false, false, true])
    }

    func test_turns_markOnlyTheRequestsThatFailed() {
        let sut = makeSUT(requests: failing(makeCompletedRequests([exact(100, 20), nil, nil]), 2))

        XCTAssertEqual(sut.turns.map(\.failed), [false, true, false])
        XCTAssertEqual(sut.turns.map(\.ranOutOfContext), [false, false, false])
    }

    func test_turns_withoutCountsAndWithoutAnOverflow_haveNotRunOutOfContext() {
        let sut = makeSUT([nil, nil])

        XCTAssertEqual(sut.turns.map(\.ranOutOfContext), [false, false])
    }

    func test_failedSlot_isTheRequestThatRanOutOfContextWithoutABar() {
        XCTAssertEqual(makeSUT([exact(100, 20), exact(130, 10), nil], overflow: overflow(at: 35)).failedSlot, 3)
    }

    func test_failedSlot_isNoneWhenTheRequestThatRanOutOfContextHasABar() {
        XCTAssertNil(makeSUT([exact(100, 20), exact(130, 10)], overflow: overflow(at: 25)).failedSlot)
        XCTAssertNil(makeSUT([exact(100, 20), nil]).failedSlot, "without an overflow")
    }

    func test_turnsWithoutInput_haveNoPrompt() {
        let sut = makeSUT([total(120), total(200)])

        XCTAssertEqual(sut.turns.map(\.prompt), [nil, nil])
        XCTAssertEqual(sut.turns.map(\.response), [nil, nil])
    }

    func test_longPrompt_isMarkedAsInTheTripPlanner() {
        let sut = makeSUT(tripPlanner, instructions: 412)

        XCTAssertEqual(sut.turns.map(\.isLongPrompt), [false, false, false, false, true])
    }

    func test_longPrompt_needsThreePromptsToCompare() {
        XCTAssertEqual(makeSUT([exact(100, 0)]).turns.map(\.isLongPrompt), [false])
        XCTAssertEqual(makeSUT([exact(100, 0), exact(110, 0), exact(500, 0)]).turns.map(\.isLongPrompt), [false, false, false])
    }

    func test_longPrompt_needsFiftyTokens() {
        let sut = makeSUT([exact(100, 0), exact(110, 0), exact(120, 0), exact(130, 0), exact(170, 0)])

        XCTAssertEqual(sut.turns.map(\.isLongPrompt), [false, false, false, false, false])
    }

    func test_longPrompt_comparesWithTheUpperMiddleOfAnEvenCount() {
        let sut = makeSUT([exact(100, 0), exact(130, 0), exact(190, 0), exact(290, 0), exact(440, 0)])

        XCTAssertEqual(sut.turns.map(\.prompt), [100, 30, 60, 100, 150])
        XCTAssertEqual(sut.turns.map(\.isLongPrompt), [false, false, false, false, false])
    }

    func test_longPrompt_leavesOutPromptsThatAreNotPositive() {
        let sut = makeSUT([exact(1000, 0), exact(500, 0), exact(100, 0), exact(110, 0), exact(170, 0)])

        XCTAssertEqual(sut.turns.map(\.prompt), [1000, -500, -400, 10, 60])
        XCTAssertEqual(sut.turns.map(\.isLongPrompt), [false, false, false, false, false])
    }

    func test_longPrompt_countsTheFirstPromptOnceTheSetupIsMeasured() {
        let usages = [exact(500, 0), exact(520, 0), exact(540, 0), exact(560, 0)]

        XCTAssertEqual(makeSUT(usages, instructions: 10, setupMeasured: true).turns.map(\.isLongPrompt), [true, false, false, false])
        XCTAssertEqual(makeSUT(usages, instructions: 10).turns.map(\.isLongPrompt), [false, false, false, false])
    }

    func test_projection_runsToTheOverflowAsInTheTripPlanner() {
        let sut = makeSUT(tripPlanner)

        XCTAssertEqual(sut.projectionStep, 335)
        XCTAssertEqual(sut.projections.map(\.number), [6, 7, 8, 9, 10])
        XCTAssertEqual(sut.projections.map(\.total), [2953, 3288, 3623, 3958, 4096])
        XCTAssertEqual(sut.projections.map(\.overflows), [false, false, false, false, true])
        XCTAssertNil(sut.crossesWarningAt)
        XCTAssertEqual(sut.crossesCriticalAt, 8)
        XCTAssertEqual(sut.overflowsAt, 10)
    }

    func test_projection_crossesEachThresholdFromBelowIt() {
        let sut = makeSUT([exact(100, 10), exact(115, 10), exact(130, 10)], contextSize: 250)

        XCTAssertEqual(sut.projections.map(\.number), [4, 5, 6, 7, 8, 9, 10, 11])
        XCTAssertEqual(sut.projections.map(\.total), [155, 170, 185, 200, 215, 230, 245, 250])
        XCTAssertEqual(sut.crossesWarningAt, 4)
        XCTAssertEqual(sut.crossesCriticalAt, 8)
        XCTAssertEqual(sut.overflowsAt, 11)
    }

    func test_projection_takesTheBudgetsThresholds() {
        let budget = ContextBudget(warning: 0.7, critical: 0.95)!

        let sut = makeSUT([exact(100, 10), exact(115, 10), exact(130, 10)], contextSize: 250, budget: budget)

        XCTAssertEqual(sut.crossesWarningAt, 6)
        XCTAssertEqual(sut.crossesCriticalAt, 10)
    }

    func test_projection_stopsAtEightRequests() {
        let sut = makeSUT([exact(100, 10), exact(115, 10), exact(130, 10)])

        XCTAssertEqual(sut.projections.map(\.total), [155, 170, 185, 200, 215, 230, 245, 260])
        XCTAssertEqual(sut.projections.map(\.overflows), Array(repeating: false, count: 8))
        XCTAssertNil(sut.overflowsAt)
    }

    func test_projection_startsAfterTheLastBarWithARequestInFlight() {
        var requests = makeCompletedRequests(tripPlanner)
        requests.append(Session.Request(id: "r6", startedAt: 60))

        let sut = makeSUT(requests: requests)

        XCTAssertEqual(sut.turns.map(\.number), [1, 2, 3, 4, 5])
        XCTAssertEqual(sut.projections.first?.number, 6)
        XCTAssertEqual(sut.projections.first?.total, 2953)
    }

    func test_projection_isNoneWithoutSomethingToProjectFrom() {
        assertNoProjection(makeSUT(tripPlanner, overflow: overflow(at: 100)))
        assertNoProjection(makeSUT([exact(100, 20)]))
        assertNoProjection(makeSUT(tripPlanner, contextSize: nil))
        assertNoProjection(makeSUT(tripPlanner, contextSize: 0))
        assertNoProjection(makeSUT([exact(100, 20), exact(90, 10)]))
        assertNoProjection(makeSUT([total(100), total(100), total(100), total(101)]))
    }

    func test_hugeSetupParts_leaveTheFirstPromptWithoutTrapping() {
        let sut = makeSUT([exact(100, 20)], instructions: .max, toolDefinitions: .max, setupMeasured: true)

        XCTAssertEqual(sut.turns.map(\.prompt), [0])
    }

    func test_projection_isNoneWhenTheStepIsTooLargeForAnInteger() {
        let sut = makeSUT([total(0), total(.max)], contextSize: .max)

        assertNoProjection(sut)
    }

    func test_projection_overflowsWhenTheTotalWouldPassTheLargestInteger() {
        let sut = makeSUT([total(0), total(.max / 2)], contextSize: .max)

        XCTAssertEqual(sut.projectionStep, Int.max / 2 + 1)
        XCTAssertEqual(sut.projections.map(\.total), [.max, .max])
        XCTAssertEqual(sut.projections.map(\.overflows), [false, true])
        XCTAssertEqual(sut.overflowsAt, 4)
    }

    func test_setup_isCopiedFromTheSession() {
        let session = makeMeasuredSession(tokens: nil, contextSize: 4096, instructions: 412, toolDefinitions: 286, outputFormat: 341, toolCount: 3)

        let sut = SessionTimeline(session: session, budget: .default)

        XCTAssertEqual(sut.instructions, 412)
        XCTAssertEqual(sut.toolDefinitions, 286)
        XCTAssertEqual(sut.toolCount, 3)
        XCTAssertEqual(sut.outputFormat, 341)
        XCTAssertEqual(sut.contextSize, 4096)
    }

    // MARK: - Helpers

    private func makeSUT(
        _ usages: [Event.TokenUsage?],
        instructions: Int? = nil,
        toolDefinitions: Int? = nil,
        outputFormat: Int? = nil,
        setupMeasured: Bool = false,
        contextSize: Int? = 4096,
        overflow: Session.Overflow? = nil,
        budget: ContextBudget = .default
    ) -> SessionTimeline {
        makeSUT(
            requests: makeCompletedRequests(usages), instructions: instructions, toolDefinitions: toolDefinitions,
            outputFormat: outputFormat, setupMeasured: setupMeasured, contextSize: contextSize, overflow: overflow, budget: budget)
    }

    private func makeSUT(
        requests: [Session.Request],
        instructions: Int? = nil,
        toolDefinitions: Int? = nil,
        outputFormat: Int? = nil,
        setupMeasured: Bool = false,
        contextSize: Int? = 4096,
        overflow: Session.Overflow? = nil,
        budget: ContextBudget = .default
    ) -> SessionTimeline {
        SessionTimeline(
            session: makeMeasuredSession(
                tokens: nil, contextSize: contextSize, overflow: overflow, requests: requests,
                instructions: instructions, toolDefinitions: toolDefinitions, outputFormat: outputFormat, setupMeasured: setupMeasured),
            budget: budget)
    }

    private func assertNoProjection(_ sut: SessionTimeline, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(sut.projections, [], file: file, line: line)
        XCTAssertNil(sut.projectionStep, file: file, line: line)
        XCTAssertNil(sut.crossesWarningAt, file: file, line: line)
        XCTAssertNil(sut.crossesCriticalAt, file: file, line: line)
        XCTAssertNil(sut.overflowsAt, file: file, line: line)
    }
}

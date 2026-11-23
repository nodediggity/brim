import XCTest
import BrimCore

final class SessionInsightsTests: XCTestCase {
    func test_rows_followTheRequestsInOrder() {
        let sut = makeSUT(tripPlanner)

        XCTAssertEqual(sut.rows.map(\.number), [1, 2, 3, 4, 5])
        XCTAssertEqual(sut.rows.map(\.request.id), ["r1", "r2", "r3", "r4", "r5"])
    }

    func test_rows_growTheContextAsInTheTripPlanner() {
        let sut = makeSUT(tripPlanner)

        XCTAssertEqual(sut.rows.map(\.growth), [1277, 249, 272, 288, 532])
        XCTAssertEqual(sut.rows.map(\.isSetup), [true, false, false, false, false])
        XCTAssertEqual(sut.rows.map(\.addedInput), [nil, 78, 84, 74, 390])
    }

    func test_setupRow_isTheFirstMeasuredRequest() {
        let sut = makeSUT([nil, exact(100, 20), exact(130, 10)])

        XCTAssertEqual(sut.rows.map(\.isSetup), [false, true, false])
        XCTAssertEqual(sut.rows.map(\.growth), [nil, 120, 20])
        XCTAssertEqual(sut.rows.map(\.addedInput), [nil, nil, 10])
    }

    func test_unmeasuredRequest_hasNoGrowthAndIsPassedOver() {
        let sut = makeSUT([exact(100, 20), Event.TokenUsage(input: 125, exactness: .exact), exact(130, 10)])

        XCTAssertEqual(sut.rows.map(\.growth), [120, nil, 20])
        XCTAssertEqual(sut.rows.map(\.addedInput), [nil, nil, 10])
    }

    func test_growth_canBeNegative() {
        let sut = makeSUT([exact(100, 20), exact(90, 10)])

        XCTAssertEqual(sut.rows.map(\.growth), [120, -20])
        XCTAssertEqual(sut.rows.map(\.addedInput), [nil, -30])
    }

    func test_totalWithoutInput_hasGrowthButNoAddedInput() {
        let sut = makeSUT([exact(100, 20), Event.TokenUsage(total: 200, exactness: .counted)])

        XCTAssertEqual(sut.rows.map(\.growth), [120, 80])
        XCTAssertEqual(sut.rows.map(\.addedInput), [nil, nil])
    }

    func test_turns_giveTheLargestAndAverageGrowthAsInTheTripPlanner() {
        let sut = makeSUT(tripPlanner)

        XCTAssertEqual(sut.largestGrowth?.number, 5)
        XCTAssertEqual(sut.averageTurnGrowth, 335.25)
    }

    func test_largestGrowth_isTheEarliestOnATie() {
        let sut = makeSUT([exact(100, 20), exact(130, 10), exact(150, 10)])

        XCTAssertEqual(sut.largestGrowth?.number, 2)
    }

    func test_oneTurn_hasAnAverageButNoLargestGrowth() {
        let sut = makeSUT([exact(100, 20), exact(130, 10)])

        XCTAssertNil(sut.largestGrowth)
        XCTAssertEqual(sut.averageTurnGrowth, 20)
    }

    func test_setupAlone_hasNoTurns() {
        let sut = makeSUT([exact(100, 20), nil])

        XCTAssertNil(sut.largestGrowth)
        XCTAssertNil(sut.averageTurnGrowth)
    }

    func test_tokensAndTurnsLeft_asInTheTripPlanner() {
        let sut = makeSUT(tripPlanner, context: 2618)

        XCTAssertEqual(sut.tokensLeft, SessionInsights.Tokens(count: 1478, exactness: .exact))
        XCTAssertEqual(sut.turnsLeft, 4)
    }

    func test_tokensLeft_isAsExactAsTheContextMeasurement() {
        let sut = makeSUT(tripPlanner, context: 2700, exactness: .estimated)

        XCTAssertEqual(sut.tokensLeft, SessionInsights.Tokens(count: 1396, exactness: .estimated))
    }

    func test_overflow_leavesNoTokensAndNoTurns() {
        let sut = makeSUT(tripPlanner, context: 4308, overflow: overflow(at: 100))

        XCTAssertEqual(sut.tokensLeft?.count, 0)
        XCTAssertNil(sut.turnsLeft)
    }

    func test_overflow_fillsTheContextWhateverItLastMeasured() {
        let sut = makeSUT(tripPlanner, context: 3000, exactness: .estimated, overflow: overflow(at: 60))

        XCTAssertEqual(sut.tokensLeft?.count, 0)
        XCTAssertEqual(sut.parts, [segment(.earlierTurns, 4096, .estimated), segment(.free, 0, .estimated)])
    }

    func test_unknownContextOrSize_leavesNoTokensOrTurns() {
        XCTAssertNil(makeSUT(tripPlanner).tokensLeft)
        XCTAssertNil(makeSUT(tripPlanner, context: 2618, contextSize: nil).tokensLeft)
        XCTAssertNil(makeSUT(tripPlanner).turnsLeft)
    }

    func test_turnsLeft_needsAPositiveAverage() {
        XCTAssertNil(makeSUT([exact(100, 20)], context: 120).turnsLeft, "no turns")
        XCTAssertNil(makeSUT([exact(100, 20), exact(90, 10)], context: 100).turnsLeft, "negative average")
        XCTAssertNil(makeSUT([exact(100, 20), exact(110, 10)], context: 120).turnsLeft, "zero average")
    }

    func test_hugeTotals_averageWithoutOverflowing() {
        let sut = makeSUT([total(0), total(.max), total(0), total(.max)])

        XCTAssertEqual(sut.averageTurnGrowth, Double(Int.max) / 3)
    }

    func test_turnsLeft_isNoneWhenTooManyForAnInt() {
        let sut = makeSUT([total(100), total(101)], context: 101, contextSize: .max)

        XCTAssertNil(sut.turnsLeft)
    }

    func test_parts_asInTheTripPlannerWithInstructions() {
        let sut = makeSUT(tripPlanner, context: 2618, instructions: 412)

        XCTAssertEqual(sut.parts, [
            segment(.instructions, 412, .counted),
            segment(.earlierTurns, 2064),
            segment(.latestResponse, 142),
            segment(.free, 1478),
        ])
    }

    func test_parts_leaveOutSetupPartsWithoutNumbers() {
        let sut = makeSUT(tripPlanner, context: 2618)

        XCTAssertEqual(sut.parts.map(\.part), [.earlierTurns, .latestResponse, .free])
    }

    func test_parts_showEverySetupPartMeasured() {
        let sut = makeSUT(tripPlanner, context: 2618, instructions: 412, toolDefinitions: 286, outputFormat: 341)

        XCTAssertEqual(sut.parts, [
            segment(.instructions, 412, .counted),
            segment(.toolDefinitions, 286, .counted),
            segment(.outputFormat, 341, .counted),
            segment(.earlierTurns, 1437),
            segment(.latestResponse, 142),
            segment(.free, 1478),
        ])
    }

    func test_parts_areCappedByWhatIsLeftOfTheContextUsed() {
        let sut = makeSUT([exact(100, 20)], context: 120, instructions: 90, toolDefinitions: 50)

        XCTAssertEqual(sut.parts, [
            segment(.instructions, 90, .counted),
            segment(.toolDefinitions, 30, .counted),
            segment(.earlierTurns, 0),
            segment(.free, 3976),
        ])
    }

    func test_parts_haveNoLatestResponseWhenTheContextIsNotTheLastRequestsTotal() {
        let sut = makeSUT(tripPlanner, context: 2700, exactness: .estimated)

        XCTAssertEqual(sut.parts, [segment(.earlierTurns, 2700, .estimated), segment(.free, 1396, .estimated)])
    }

    func test_parts_haveNoLatestResponseWhenATranscriptMeasuresTheLastRequestsTotal() {
        let sut = makeSUT(tripPlanner, context: 2618, basis: .transcript)

        XCTAssertEqual(sut.parts, [segment(.earlierTurns, 2618), segment(.free, 1478)])
    }

    func test_parts_takeTheLatestResponseFromTheRequestThatCompletedLast() {
        var session = makeSession(tripPlanner, context: 2086)
        session.requests[3].completedAt = 70

        XCTAssertEqual(SessionInsights(session: session).parts, [
            segment(.earlierTurns, 1872),
            segment(.latestResponse, 214),
            segment(.free, 2010),
        ])
    }

    func test_parts_leaveNoFreeSpaceWhenTheContextIsAboveItsSize() {
        let sut = makeSUT(tripPlanner, context: 4308)

        XCTAssertEqual(sut.parts, [segment(.earlierTurns, 4096), segment(.free, 0)])
    }

    func test_parts_areEmptyWithoutAContextOrASize() {
        XCTAssertEqual(makeSUT(tripPlanner).parts, [])
        XCTAssertEqual(makeSUT(tripPlanner, context: 2618, contextSize: nil).parts, [])
    }

    func test_overflowRequest_isTheLastRequestStartedByTheOverflow() {
        XCTAssertEqual(makeSUT(tripPlanner, overflow: overflow(at: 55)).overflowRequest, 5)
        XCTAssertEqual(makeSUT(tripPlanner, overflow: overflow(at: 30)).overflowRequest, 3, "started at the overflow")
    }

    func test_overflowRequest_leavesOutRequestsStartedAfterTheOverflow() {
        let sut = makeSUT(tripPlanner, overflow: overflow(at: 35))

        XCTAssertEqual(sut.overflowRequest, 3)
    }

    func test_overflowRequest_isNoneWithoutAnOverflowOrARequestStartedByIt() {
        XCTAssertNil(makeSUT(tripPlanner).overflowRequest)
        XCTAssertNil(makeSUT(tripPlanner, overflow: overflow(at: 5)).overflowRequest)
    }

    // MARK: - Helpers

    /// The trip planner: five exact requests in a 4096-token context, totals 1277, 1526, 1798, 2086 and 2618.
    private let tripPlanner = [exact(1121, 156), exact(1355, 171), exact(1610, 188), exact(1872, 214), exact(2476, 142)]

    private func makeSUT(
        _ usages: [Event.TokenUsage?],
        context: Int? = nil,
        exactness: Event.Exactness = .exact,
        basis: Session.Context.Basis = .request,
        contextSize: Int? = 4096,
        overflow: Session.Overflow? = nil,
        instructions: Int? = nil,
        toolDefinitions: Int? = nil,
        outputFormat: Int? = nil
    ) -> SessionInsights {
        SessionInsights(session: makeSession(
            usages, context: context, exactness: exactness, basis: basis, contextSize: contextSize, overflow: overflow,
            instructions: instructions, toolDefinitions: toolDefinitions, outputFormat: outputFormat))
    }

    private func makeSession(
        _ usages: [Event.TokenUsage?],
        context: Int? = nil,
        exactness: Event.Exactness = .exact,
        basis: Session.Context.Basis = .request,
        contextSize: Int? = 4096,
        overflow: Session.Overflow? = nil,
        instructions: Int? = nil,
        toolDefinitions: Int? = nil,
        outputFormat: Int? = nil
    ) -> Session {
        var session = makeSessionWithRequests(usages, contextSize: contextSize)
        session.instructionsTokens = instructions
        session.toolDefinitionsTokens = toolDefinitions
        session.outputFormatTokens = outputFormat
        session.context = context.map { Session.Context(tokens: $0, exactness: exactness, basis: basis, timestamp: 100) }
        session.overflow = overflow
        return session
    }
}

private func exact(_ input: Int, _ output: Int) -> Event.TokenUsage {
    Event.TokenUsage(input: input, output: output, total: input + output, exactness: .exact)
}

private func total(_ total: Int) -> Event.TokenUsage {
    Event.TokenUsage(total: total, exactness: .exact)
}

private func segment(_ part: SessionInsights.Part, _ count: Int, _ exactness: Event.Exactness = .exact) -> SessionInsights.Segment {
    SessionInsights.Segment(part: part, tokens: SessionInsights.Tokens(count: count, exactness: exactness))
}

private func overflow(at timestamp: Double) -> Session.Overflow {
    Session.Overflow(tokenCount: 4308, contextSize: 4096, timestamp: timestamp)
}

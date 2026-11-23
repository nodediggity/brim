import XCTest
import BrimCore

final class SessionTimelineTests: XCTestCase {
    func test_bars_holdEachRequestsContextAsInTheTripPlanner() {
        let sut = makeSUT(tripPlanner, instructions: 412)

        XCTAssertEqual(sut.bars.map(\.number), [1, 2, 3, 4, 5])
        XCTAssertEqual(sut.bars.map(\.total), [1277, 1526, 1798, 2086, 2618])
        XCTAssertEqual(sut.bars.last?.segments, [
            segment(.instructions, 412, .counted),
            segment(.earlierTurns, 2064),
            segment(.latestResponse, 142),
        ])
    }

    func test_bars_splitOutEachMeasuredSetupPart() {
        let sut = makeSUT(tripPlanner, instructions: 412, toolDefinitions: 286, outputFormat: 341)

        XCTAssertEqual(sut.bars.last?.segments, [
            segment(.instructions, 412, .counted),
            segment(.toolDefinitions, 286, .counted),
            segment(.outputFormat, 341, .counted),
            segment(.earlierTurns, 1437),
            segment(.latestResponse, 142),
        ])
    }

    func test_bars_capEachSetupPartByTheRoomLeft() {
        let sut = makeSUT([exact(100, 20)], instructions: 90, toolDefinitions: 50, outputFormat: 30)

        XCTAssertEqual(sut.bars.map(\.segments), [[
            segment(.instructions, 90, .counted),
            segment(.toolDefinitions, 10, .counted),
            segment(.earlierTurns, 0),
            segment(.latestResponse, 20),
        ]])
        XCTAssertEqual(sut.bars.map(\.total), [120])
    }

    func test_bars_takeTheRequestsExactness() {
        let sut = makeSUT([Event.TokenUsage(input: 100, output: 20, total: 120, exactness: .estimated)], instructions: 40)

        XCTAssertEqual(sut.bars.map(\.segments), [[
            segment(.instructions, 40, .counted),
            segment(.earlierTurns, 60, .estimated),
            segment(.latestResponse, 20, .estimated),
        ]])
    }

    func test_bars_skipRequestsInFlightOrWithoutATotal() {
        var requests = makeCompletedRequests([exact(100, 20), nil, Event.TokenUsage(input: 125, exactness: .exact), exact(130, 10)])
        requests.append(Session.Request(id: "r5", startedAt: 50, usage: exact(150, 10)))

        let sut = SessionTimeline(session: makeMeasuredSession(tokens: nil, requests: requests), budget: .default)

        XCTAssertEqual(sut.bars.map(\.number), [1, 4])
        XCTAssertEqual(sut.bars.map(\.total), [120, 140])
    }

    func test_bars_takeNoMoreResponseThanTheTotal() {
        let sut = makeSUT([Event.TokenUsage(output: 50, total: 30, exactness: .exact)])

        XCTAssertEqual(sut.bars.map(\.segments), [[segment(.earlierTurns, 0), segment(.latestResponse, 30)]])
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

        let sut = SessionTimeline(session: makeMeasuredSession(tokens: nil, requests: requests), budget: .default)

        XCTAssertEqual(sut.turns.map(\.number), [1, 2, 3])
        XCTAssertEqual(sut.turns.map(\.prompt), [100, nil, 10])
        XCTAssertEqual(sut.turns.map(\.response), [20, nil, 10])
        XCTAssertEqual(sut.turns.map(\.exactness), [.exact, nil, .exact])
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

    func test_longPrompt_countsTheFirstPromptOnceTheSetupIsMeasured() {
        let usages = [exact(500, 0), exact(520, 0), exact(540, 0), exact(560, 0)]

        XCTAssertEqual(makeSUT(usages, instructions: 10, setupMeasured: true).turns.map(\.isLongPrompt), [true, false, false, false])
        XCTAssertEqual(makeSUT(usages, instructions: 10).turns.map(\.isLongPrompt), [false, false, false, false])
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
        setupMeasured: Bool = false
    ) -> SessionTimeline {
        SessionTimeline(
            session: makeMeasuredSession(
                tokens: nil, requests: makeCompletedRequests(usages),
                instructions: instructions, toolDefinitions: toolDefinitions, outputFormat: outputFormat, setupMeasured: setupMeasured),
            budget: .default)
    }
}

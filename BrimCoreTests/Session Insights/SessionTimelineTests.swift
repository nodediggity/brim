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

    // MARK: - Helpers

    private func makeSUT(
        _ usages: [Event.TokenUsage?],
        instructions: Int? = nil,
        toolDefinitions: Int? = nil,
        outputFormat: Int? = nil
    ) -> SessionTimeline {
        SessionTimeline(
            session: makeMeasuredSession(
                tokens: nil, requests: makeCompletedRequests(usages),
                instructions: instructions, toolDefinitions: toolDefinitions, outputFormat: outputFormat),
            budget: .default)
    }
}

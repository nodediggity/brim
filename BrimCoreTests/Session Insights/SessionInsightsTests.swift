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

    // MARK: - Helpers

    /// The trip planner: five exact requests in a 4096-token context, totals 1277, 1526, 1798, 2086 and 2618.
    private let tripPlanner = [exact(1121, 156), exact(1355, 171), exact(1610, 188), exact(1872, 214), exact(2476, 142)]

    private func makeSUT(_ usages: [Event.TokenUsage?]) -> SessionInsights {
        SessionInsights(session: makeSessionWithRequests(usages))
    }
}

private func exact(_ input: Int, _ output: Int) -> Event.TokenUsage {
    Event.TokenUsage(input: input, output: output, total: input + output, exactness: .exact)
}

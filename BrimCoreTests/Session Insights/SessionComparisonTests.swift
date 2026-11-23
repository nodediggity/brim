import XCTest
import BrimCore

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

    // MARK: - Helpers

    /// The trip planner without the output format from request 2 on: 341 fewer input tokens each.
    private let runB = [exact(1121, 156), exact(1014, 171), exact(1269, 188), exact(1531, 214), exact(2135, 142)]

    private func makeSUT(a: [Event.TokenUsage?], b: [Event.TokenUsage?], budget: ContextBudget = .default) -> SessionComparison {
        SessionComparison(
            a: makeMeasuredSession(tokens: nil, requests: makeCompletedRequests(a)),
            b: makeMeasuredSession(tokens: nil, requests: makeCompletedRequests(b)),
            budget: budget)
    }

    private func tokens(_ count: Int, _ exactness: Event.Exactness = .exact) -> SessionInsights.Tokens {
        SessionInsights.Tokens(count: count, exactness: exactness)
    }
}

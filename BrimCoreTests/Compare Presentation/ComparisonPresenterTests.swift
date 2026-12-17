import BrimCore
import Foundation
import XCTest

final class ComparisonPresenterTests: XCTestCase {
    func test_banner_givesTheRelativeDifferenceAndTheSummary() {
        let comparison = designComparison()

        let banner = map(comparison).banner

        XCTAssertEqual(banner.headline, ComparisonViewModel.Headline(direction: .less, percent: "13%", word: "less"))
        XCTAssertEqual(banner.summary, SessionComparisonPresenter.summary(of: comparison, locale: english))
        XCTAssertEqual(banner.accessibilityLabel, "13% less. " + banner.summary)
    }

    func test_banner_saysMoreWhenBIsLarger() {
        let banner = map(SessionComparison(a: run(runB), b: run(tripPlanner), budget: .default)).banner

        XCTAssertEqual(banner.headline, ComparisonViewModel.Headline(direction: .more, percent: "15%", word: "more"))
    }

    func test_banner_hasNoHeadlineWithoutADifference() {
        let banner = map(SessionComparison(a: run(tripPlanner), b: run(tripPlanner), budget: .default)).banner

        XCTAssertNil(banner.headline)
        XCTAssertEqual(banner.accessibilityLabel, banner.summary)
    }

    func test_banner_hasNoHeadlineWhenNothingIsCompared() {
        let banner = map(SessionComparison(a: run([]), b: run(tripPlanner), budget: .default)).banner

        XCTAssertNil(banner.headline)
        XCTAssertEqual(banner.summary, "Not enough requests with token counts to compare yet.")
    }

    func test_banner_hasNoHeadlineWhenTheDifferenceRoundsToNone() {
        let a = run([exact(10_000, 0)])
        let b = run([exact(9_990, 0)])

        let banner = map(SessionComparison(a: a, b: b, budget: .default)).banner

        XCTAssertNil(banner.headline)
        XCTAssertEqual(banner.accessibilityLabel, banner.summary)
    }

    func test_banner_hasNoHeadlineWhenNothingIsComparedEvenWithMeasuredContexts() {
        let unmeasured = makeMeasuredSession(tokens: 3_000, requests: makeCompletedRequests([nil]))

        let banner = map(SessionComparison(a: unmeasured, b: run(tripPlanner), budget: .default)).banner

        XCTAssertNil(banner.headline)
    }

    func test_runCards_giveTheContextAtTheComparedRequest() {
        let content = map(designComparison())

        XCTAssertEqual(
            content.a,
            ComparisonViewModel.RunCard(
                title: "Run A · context used", context: "2,618", contextToolTip: "Exact: reported by the Foundation Models framework.",
                fill: "64%", level: .warning, barFraction: 2618 / 4096, warningFraction: 0.6, caption: "About 4 turns left", ranOut: false,
                accessibilityLabel: "Run A · context used, 2,618 tokens, exact, 64%, About 4 turns left"))
        XCTAssertEqual(content.b.title, "Run B · context used")
        XCTAssertEqual(content.b.context, "2,277")
        XCTAssertEqual(content.b.fill, "56%")
        XCTAssertEqual(content.b.level, .ok)
        XCTAssertEqual(content.b.caption, "About 7 turns left")
    }

    func test_runCard_saysWhenTheRunRanOutOfContext() {
        let overflowed = makeMeasuredSession(
            tokens: nil, contextSize: 2000, overflow: overflow(at: 100), requests: makeCompletedRequests(tripPlanner))

        let card = map(SessionComparison(a: overflowed, b: run(tripPlanner), budget: .default)).a

        XCTAssertEqual(card.caption, "Ran out of context")
        XCTAssertTrue(card.ranOut)
        XCTAssertEqual(card.level, .exceeded)
        XCTAssertEqual(card.barFraction, 1)
    }

    func test_runCard_saysWhenTheRunsLatestRequestFailed() {
        let failed = makeMeasuredSession(tokens: nil, requests: failing(makeCompletedRequests(tripPlanner + [nil]), 6))

        let card = map(SessionComparison(a: failed, b: run(tripPlanner), budget: .default)).a

        XCTAssertEqual(card.caption, "Request 6 failed")
        XCTAssertFalse(card.ranOut)
    }

    func test_runCard_countsOneTurnLeft() {
        let short = makeMeasuredSession(tokens: nil, contextSize: 350, requests: makeCompletedRequests([exact(100, 0), exact(200, 0)]))

        XCTAssertEqual(map(SessionComparison(a: short, b: short, budget: .default)).a.caption, "About 1 turn left")
    }

    func test_runCard_withUnknownContext() {
        let card = map(SessionComparison(a: makeMeasuredSession(tokens: nil, contextSize: nil), b: run(tripPlanner), budget: .default)).a

        XCTAssertEqual(card.context, "—")
        XCTAssertEqual(card.contextToolTip, "No token count for this item.")
        XCTAssertEqual(card.fill, "—")
        XCTAssertEqual(card.level, .unknown)
        XCTAssertEqual(card.barFraction, 0)
        XCTAssertNil(card.caption)
        XCTAssertEqual(card.accessibilityLabel, "Run A · context used, unknown")
    }

    func test_differenceCard_givesTheDifferenceAndWhatChanged() {
        let card = map(designComparison()).difference

        XCTAssertEqual(
            card,
            ComparisonViewModel.DifferenceCard(
                title: "Difference", value: "-341", valueToolTip: "Exact: reported by the Foundation Models framework.", percent: "-13%",
                direction: .less,
                lines: ["Output format: 341 \u{2192} 0 (-341)", "-341 input tokens per request from request 2 on"],
                accessibilityLabel:
                    "Difference, -341 tokens, exact, -13%, Output format: 341 \u{2192} 0 (-341), -341 input tokens per request from request 2 on"))
    }

    func test_differenceCard_signsAnIncrease() {
        let card = map(SessionComparison(a: run(runB), b: run(tripPlanner), budget: .default)).difference

        XCTAssertEqual(card.value, "+341")
        XCTAssertEqual(card.percent, "+15%")
        XCTAssertEqual(card.direction, .more)
    }

    func test_differenceCard_withNoDifference() {
        let card = map(SessionComparison(a: run(tripPlanner), b: run(tripPlanner), budget: .default)).difference

        XCTAssertEqual(card.value, "0")
        XCTAssertEqual(card.percent, "0%")
        XCTAssertNil(card.direction)
        XCTAssertEqual(card.lines, [])
    }

    func test_differenceCard_withUnknownContext() {
        let card = map(SessionComparison(a: makeMeasuredSession(tokens: nil), b: run(tripPlanner), budget: .default)).difference

        XCTAssertEqual(card.value, "—")
        XCTAssertNil(card.percent)
        XCTAssertNil(card.direction)
        XCTAssertEqual(card.valueToolTip, "No token count for this item.")
        XCTAssertEqual(card.accessibilityLabel, "Difference, unknown")
    }

    func test_differenceCard_takesTheLessExactSidesExactness() {
        let counted = run(tripPlanner.map { Event.TokenUsage(input: $0.input, output: $0.output, total: $0.total, exactness: .counted) })

        let card = map(SessionComparison(a: counted, b: run(runB), budget: .default)).difference

        XCTAssertEqual(card.valueToolTip, "Counted: measured with tokenCount(for:). May omit framework overhead.")
    }

    func test_differenceCard_marksAPartNotMeasured() {
        let a = run(tripPlanner)
        let b = run(tripPlanner, toolDefinitions: 50, setupMeasured: true)

        XCTAssertEqual(map(SessionComparison(a: a, b: b, budget: .default)).difference.lines, ["Tool descriptions: — \u{2192} 50 (+50)"])
    }

    func test_differenceCard_saysWhenTheRunsHaveDifferentLengths() {
        let card = map(SessionComparison(a: run(tripPlanner), b: run(Array(tripPlanner.prefix(3))), budget: .default)).difference

        XCTAssertEqual(card.lines, ["Compared after 3 requests: the runs have 5 and 3 measured."])
    }

    func test_differenceCard_saysWhenOneRequestIsCompared() {
        let card = map(SessionComparison(a: run(tripPlanner), b: run(Array(tripPlanner.prefix(1))), budget: .default)).difference

        XCTAssertEqual(card.lines, ["Compared after 1 request: the runs have 5 and 1 measured."])
    }

    func test_differenceCard_countsMeasuredRequestsWhenTheRunsDiffer() {
        let a = run(Array(tripPlanner.prefix(3)) + [nil])
        let b = run(Array(tripPlanner.prefix(4)))

        XCTAssertEqual(
            map(SessionComparison(a: a, b: b, budget: .default)).difference.lines.last, "Compared after 3 requests: the runs have 3 and 4 measured.")
    }

    func test_differenceCard_saysNothingOfAnUnmeasuredRequestWhenTheMeasuredOnesMatch() {
        let a = run(Array(tripPlanner.prefix(3)) + [nil])
        let b = run(Array(tripPlanner.prefix(3)))

        XCTAssertEqual(map(SessionComparison(a: a, b: b, budget: .default)).difference.lines, [])
    }

    func test_table_isTitledWithItsLegendAndHeadings() {
        let table = map(designComparison()).table

        XCTAssertEqual(table.title, "Input tokens per request")
        XCTAssertEqual([table.legendA, table.legendB], ["Run A", "Run B"])
        XCTAssertEqual([table.numberHeading, table.aHeading, table.bHeading, table.deltaHeading], ["#", "A", "B", "Δ"])
    }

    func test_tableRows_pairEachRunsInputWithTheirDifference() {
        let rows = map(designComparison()).table.rows

        XCTAssertEqual(rows.count, 5)
        XCTAssertEqual(
            rows[0],
            ComparisonViewModel.Row(
                number: "1", aFraction: 1121.0 / 2476, bFraction: 1121.0 / 2476, a: "1,121", b: "1,121", delta: "0", direction: nil,
                aToolTip: exactToolTip, bToolTip: exactToolTip, deltaToolTip: exactToolTip,
                accessibilityLabel: "Request 1, run A 1,121, run B 1,121, no difference, exact"))
        XCTAssertEqual(rows[1].delta, "-341")
        XCTAssertEqual(rows[1].direction, .less)
        XCTAssertEqual(rows[4].aFraction, 1)
        XCTAssertEqual(rows[4].bFraction, 2135.0 / 2476)
    }

    func test_tableRows_signAnIncrease() {
        let row = map(SessionComparison(a: run(runB), b: run(tripPlanner), budget: .default)).table.rows[1]

        XCTAssertEqual(row.delta, "+341")
        XCTAssertEqual(row.direction, .more)
        XCTAssertEqual(row.accessibilityLabel, "Request 2, run A 1,014, run B 1,355, difference +341, exact")
    }

    func test_tableRows_beyondTheShorterRunHaveNoInputOrDifference() {
        let row = map(SessionComparison(a: run(tripPlanner), b: run(Array(tripPlanner.prefix(3))), budget: .default)).table.rows[3]

        XCTAssertEqual(
            row,
            ComparisonViewModel.Row(
                number: "4", aFraction: 1872.0 / 2476, bFraction: 0, a: "1,872", b: "—", delta: "—", direction: nil,
                aToolTip: exactToolTip, bToolTip: nil, deltaToolTip: nil, accessibilityLabel: "Request 4, run A 1,872, run B none, exact"))
    }

    func test_tableRows_giveTheLessExactInputsExactness() {
        let counted = run(tripPlanner.map { Event.TokenUsage(input: $0.input, output: $0.output, total: $0.total, exactness: .counted) })

        let row = map(SessionComparison(a: counted, b: run(runB), budget: .default)).table.rows[0]

        XCTAssertEqual(row.aToolTip, "Counted: measured with tokenCount(for:). May omit framework overhead.")
        XCTAssertEqual(row.bToolTip, exactToolTip)
        XCTAssertEqual(row.deltaToolTip, "Counted: measured with tokenCount(for:). May omit framework overhead.")
        XCTAssertEqual(row.accessibilityLabel, "Request 1, run A 1,121, run B 1,121, no difference, counted")
    }

    func test_tableRows_withNoInputDrawNoBars() {
        let noInput = [Event.TokenUsage(input: 0, output: 10, total: 10, exactness: .exact)]

        let row = map(SessionComparison(a: run(noInput), b: run(noInput), budget: .default)).table.rows[0]

        XCTAssertEqual(row.aFraction, 0)
        XCTAssertEqual(row.bFraction, 0)
    }

    func test_numbers_areGroupedForTheLocale() {
        let content = map(designComparison(), locale: Locale(identifier: "de_DE"))

        XCTAssertEqual(content.a.context, "2.618")
        XCTAssertEqual(content.table.rows[4].a, "2.476")
        XCTAssertEqual(content.difference.lines, ["Output format: 341 \u{2192} 0 (-341)", "-341 input tokens per request from request 2 on"])
    }

    // MARK: - Helpers

    private let english = Locale(identifier: "en_GB")
    private let exactToolTip = "Exact: reported by the Foundation Models framework."

    /// The trip planner without the output format from request 2 on: 341 fewer input tokens each.
    private let runB = [exact(1121, 156), exact(1014, 171), exact(1269, 188), exact(1531, 214), exact(2135, 142)]

    private func map(_ comparison: SessionComparison, locale: Locale? = nil) -> ComparisonViewModel {
        ComparisonPresenter.map(comparison, budget: .default, locale: locale ?? english)
    }

    /// The design's two runs: the trip planner, then the same without its output format.
    private func designComparison() -> SessionComparison {
        SessionComparison(a: run(tripPlanner, outputFormat: 341, setupMeasured: true), b: run(runB, setupMeasured: true), budget: .default)
    }

    private func run(_ usages: [Event.TokenUsage?], toolDefinitions: Int? = nil, outputFormat: Int? = nil, setupMeasured: Bool = false) -> Session {
        makeMeasuredSession(
            tokens: nil, requests: makeCompletedRequests(usages), toolDefinitions: toolDefinitions, outputFormat: outputFormat,
            setupMeasured: setupMeasured)
    }
}

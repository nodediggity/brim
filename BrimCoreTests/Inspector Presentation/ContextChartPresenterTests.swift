import BrimCore
import Foundation
import XCTest

final class ContextChartPresenterTests: XCTestCase {
    func test_title_andLegendOfEachPartShownAndTheProjection() {
        let sut = map(tripPlanner, instructions: 412, toolDefinitions: 286, outputFormat: 341)

        XCTAssertEqual(sut.title, "Context after each request")
        XCTAssertEqual(
            sut.legend,
            [
                legend(.part(.instructions), "Instructions"), legend(.part(.toolDefinitions), "Tools"),
                legend(.part(.outputFormat), "Output format"), legend(.part(.earlierTurns), "Earlier turns"),
                legend(.part(.latestResponse), "Latest response"), legend(.projected, "Projected"),
            ])
    }

    func test_legend_leavesOutSetupNotMeasuredAndAProjectionNotMade() {
        let sut = map([exact(1121, 156), nil], overflow: overflow(at: 25))

        XCTAssertEqual(sut.legend, [legend(.part(.earlierTurns), "Earlier turns"), legend(.part(.latestResponse), "Latest response")])
    }

    func test_axis_marksTheSizeTheThresholdsAndZero() throws {
        let plot = try plot(map(tripPlanner))

        XCTAssertEqual(
            plot.axis,
            [
                ContextChartViewModel.AxisMark(label: "4,096", position: 1, style: .size),
                ContextChartViewModel.AxisMark(label: "85%", position: 0.85, style: .critical),
                ContextChartViewModel.AxisMark(label: "60%", position: 0.6, style: .warning),
                ContextChartViewModel.AxisMark(label: "0", position: 0, style: .zero),
            ])
    }

    func test_plot_isSpokenWithTheThresholds() throws {
        let plot = try plot(map(tripPlanner))

        XCTAssertEqual(plot.accessibilityLabel, "Context after each request; warning from 60%, critical from 85%")
    }

    func test_bars_stackEachRequestsLayersAndLabelOnlyTheLatestTotal() throws {
        let bars = try plot(map(tripPlanner, instructions: 412)).slots.compactMap(bar)

        XCTAssertEqual(bars.map(\.number), ["1", "2", "3", "4", "5"])
        XCTAssertEqual(bars.map(\.totalLabel), [nil, nil, nil, nil, "2,618"])
        XCTAssertEqual(
            bars.last?.layers,
            [
                layer(.instructions, 412), layer(.earlierTurns, 2064), layer(.latestResponse, 142),
            ])
    }

    func test_bars_leaveOutALayerWithoutTokens() throws {
        let bars = try plot(map([exact(100, 0)])).slots.compactMap(bar)

        XCTAssertEqual(bars.first?.layers, [layer(.earlierTurns, 100)])
    }

    func test_bars_giveTheirExactnessInTheirToolTipAndWhenSpoken() throws {
        let bar = try XCTUnwrap(plot(map(tripPlanner, instructions: 412)).slots.compactMap(bar).last)

        XCTAssertEqual(bar.toolTip, "Exact: reported by the Foundation Models framework.")
        XCTAssertEqual(bar.accessibilityLabel, "Request 5, 2,618 tokens, exact; Instructions 412, Earlier turns 2,064, Latest response 142")
    }

    func test_projections_followTheLastBarRedFromTheCriticalThresholdAndMarkTheOverflow() throws {
        let projected = try plot(map(tripPlanner)).slots.compactMap(projection)

        XCTAssertEqual(projected.map(\.number), ["6", "7", "8", "9", "10"])
        XCTAssertEqual(projected.map(\.height), [2953, 3288, 3623, 3958, 4096].map { Double($0) / 4096 })
        XCTAssertEqual(projected.map(\.isAlarming), [false, false, true, true, true])
        XCTAssertEqual(projected.map(\.overflowLabel), [nil, nil, nil, nil, "overflow"])
        XCTAssertEqual(projected.first?.accessibilityLabel, "Request 6, projected, 2,953 tokens, estimated")
        XCTAssertEqual(projected.last?.accessibilityLabel, "Request 10, projected to run out of context")
    }

    func test_footnote_statesTheStepAndWhereTheProjectionCrossesAndOverflows() throws {
        XCTAssertEqual(
            try plot(map(tripPlanner)).footnote,
            .projection("Projection at +335 tokens per request (estimate): crosses 85% on request 8, overflows on request 10."))
    }

    func test_footnote_saysWhenNothingIsCrossedWithinTheProjection() throws {
        XCTAssertEqual(
            try plot(map([exact(100, 10), exact(150, 10)], contextSize: 100_000)).footnote,
            .projection("Projection at +50 tokens per request (estimate): no overflow within 8 more requests."))
    }

    func test_failedSlot_followsTheBarsWithTheCountTheRequestNeeded() throws {
        let plot = try plot(map(Array(tripPlanner.prefix(3)) + [nil], overflow: overflow(at: 45)))

        XCTAssertEqual(plot.slots.compactMap(bar).map(\.number), ["1", "2", "3"])
        XCTAssertEqual(
            plot.slots.last,
            .failed(
                ContextChartViewModel.Failed(
                    number: "4", label: "needed 4,308", accessibilityLabel: "Request 4 ran out of context, needed 4,308 tokens")))
        XCTAssertEqual(plot.footnote, .failure("Request 4 ran out of context."))
    }

    func test_failedSlot_withoutACountSaysOverflow() throws {
        let overflow = Session.Overflow(tokenCount: nil, contextSize: 4096, timestamp: 25)

        let plot = try plot(map([exact(1121, 156), nil], overflow: overflow))

        XCTAssertEqual(
            plot.slots.last,
            .failed(
                ContextChartViewModel.Failed(
                    number: "2", label: "overflow", accessibilityLabel: "Request 2 ran out of context")))
    }

    func test_content_withoutACountOrASizeSaysSo() {
        XCTAssertEqual(map([]).content, .empty("No completed request with token counts yet."))
        XCTAssertEqual(map(tripPlanner, contextSize: nil).content, .empty("The context window's size isn't known yet."))
    }

    func test_content_ofFailedRequestsOnly_doesNotBlameTheRuntime() {
        XCTAssertEqual(map([nil], failed: [1]).content, .empty("No completed request with token counts yet."))
    }

    func test_footnote_withoutAProjection_saysTheLatestRequestFailed() throws {
        XCTAssertEqual(try plot(map([exact(100, 20), nil], failed: [2])).footnote, .failure("Request 2 failed."))
        XCTAssertNil(try plot(map([exact(100, 20), nil], failed: [1])).footnote, "a failure is history once a later request ends")
    }

    func test_content_ofARuntimeWithoutCountsPerRequestSaysSo() {
        XCTAssertEqual(map([nil, nil]).content, .empty("This session's runtime logs no token counts per request."))
    }

    func test_numbers_areFormattedForTheLocale() throws {
        let plot = try plot(map(tripPlanner, locale: Locale(identifier: "de_DE")))

        XCTAssertEqual(plot.axis.map(\.label), ["4.096", "85\u{00A0}%", "60\u{00A0}%", "0"])
        XCTAssertEqual(plot.slots.compactMap(bar).last?.totalLabel, "2.618")
    }

    // MARK: - Helpers

    private func map(
        _ usages: [Event.TokenUsage?], instructions: Int? = nil, toolDefinitions: Int? = nil, outputFormat: Int? = nil,
        contextSize: Int? = 4096, overflow: Session.Overflow? = nil, failed: [Int] = [], locale: Locale = Locale(identifier: "en_GB")
    ) -> ContextChartViewModel {
        let requests = makeCompletedRequests(usages).enumerated().map { index, request in
            var request = request
            request.failed = failed.contains(index + 1)
            return request
        }
        let session = makeMeasuredSession(
            tokens: nil, contextSize: contextSize, overflow: overflow, requests: requests,
            instructions: instructions, toolDefinitions: toolDefinitions, outputFormat: outputFormat, setupMeasured: instructions != nil)
        return ContextChartPresenter.map(session: session, budget: .default, locale: locale)
    }

    private func plot(_ chart: ContextChartViewModel, file: StaticString = #filePath, line: UInt = #line) throws -> ContextChartViewModel.Plot {
        guard case .plot(let plot) = chart.content else {
            XCTFail("No plot: \(chart.content)", file: file, line: line)
            throw CancellationError()
        }
        return plot
    }

    private func bar(_ slot: ContextChartViewModel.Slot) -> ContextChartViewModel.Bar? {
        if case .bar(let bar) = slot { bar } else { nil }
    }

    private func projection(_ slot: ContextChartViewModel.Slot) -> ContextChartViewModel.Projected? {
        if case .projected(let projected) = slot { projected } else { nil }
    }

    private func legend(_ key: ContextChartViewModel.LegendKey, _ title: String) -> ContextChartViewModel.LegendEntry {
        ContextChartViewModel.LegendEntry(key: key, title: title)
    }

    private func layer(_ part: SessionInsights.Part, _ count: Int) -> ContextChartViewModel.Layer {
        ContextChartViewModel.Layer(part: part, height: Double(count) / 4096)
    }
}

import BrimCore
import Foundation
import XCTest

final class TimingPresenterTests: XCTestCase {
    func test_chart_isTitledWithItsLegend() {
        let chart = chart([request(1, duration: 1400)])

        XCTAssertEqual(chart.title, "Time per request")
        XCTAssertEqual(chart.firstTokenTitle, "First token")
        XCTAssertEqual(chart.restTitle, "Rest of the response")
    }

    func test_chart_barsEachRequestWithADurationAgainstTheLongest() throws {
        let bars = try bars(
            chart([
                request(1, duration: 1400, firstToken: 350), request(2), request(3, duration: 2800, completed: false),
            ]))

        XCTAssertEqual(bars.map(\.number), ["1", "3"])
        XCTAssertEqual(bars.map(\.duration), ["1.4 s", "2.8 s"])
        XCTAssertEqual(bars.map(\.height), [0.5, 1])
        XCTAssertEqual(bars.map(\.firstTokenShare), [0.25, nil])
        XCTAssertEqual(bars.map(\.accessibilityLabel), ["Request 1, 1.4 s, first token after 350 ms", "Request 3, 2.8 s"])
    }

    func test_chart_capsTheFirstTokenAtTheDuration() throws {
        let bar = try bars(chart([request(1, duration: 500, firstToken: 900)])).first

        XCTAssertEqual(bar?.firstTokenShare, 1)
        XCTAssertEqual(bar?.accessibilityLabel, "Request 1, 500 ms, first token after 500 ms")
    }

    func test_chart_withoutADurationSaysSo() {
        XCTAssertEqual(chart([request(1)]).content, .empty("No completed request with timing yet."))
    }

    func test_chart_notesWhenNoRequestHasItsFirstToken() {
        let note = "Time to first token comes from the unified log (tier A); the probe doesn't measure it."

        XCTAssertEqual(chart([request(1, duration: 1400)]).note, note)
        XCTAssertNil(chart([request(1, duration: 1400, firstToken: 300), request(2, duration: 900)]).note)
    }

    func test_table_isTitledWithItsColumns() {
        let table = table([])

        XCTAssertEqual(table.title, "Timing")
        XCTAssertEqual(table.numberHeader, "#")
        XCTAssertEqual(table.durationHeader, "Duration")
        XCTAssertEqual(table.firstTokenHeader, "First token")
        XCTAssertEqual(table.cachedHeader, "Input cached")
    }

    func test_table_listsCompletedRequestsNewestFirst() {
        let table = table([
            request(1, duration: 1400, input: 1000, cached: 0), request(2, duration: 650, firstToken: 520, input: 1200, cached: 1008),
            request(3, duration: 900, completed: false),
        ])

        XCTAssertEqual(
            table.rows,
            [
                TimingTableViewModel.Row(
                    number: "2", duration: "650 ms", firstToken: "520 ms", cachedShare: 0.84, cached: "84%",
                    accessibilityLabel: "Request 2, 650 ms, first token after 520 ms, 84% of the input cached"),
                TimingTableViewModel.Row(
                    number: "1", duration: "1.4 s", firstToken: "—", cachedShare: 0, cached: "0%",
                    accessibilityLabel: "Request 1, 1.4 s, 0% of the input cached"),
            ])
    }

    func test_table_speaksARowWithoutItsTimingOrCountsAsUnknown() {
        XCTAssertEqual(table([request(1)]).rows.map(\.accessibilityLabel), ["Request 1, duration unknown"])
    }

    func test_durations_belowZeroAreUnknown() throws {
        let table = table([request(1, duration: -5, firstToken: -1)])

        XCTAssertEqual(table.rows.map(\.duration), ["—"])
        XCTAssertEqual(table.rows.map(\.firstToken), ["—"])
    }

    func test_durations_outOfRangeAreUnknown() throws {
        let table = table([request(1, duration: .infinity, firstToken: -1e300), request(2, duration: .nan, firstToken: 1e300)])

        XCTAssertEqual(table.rows.map(\.duration), ["—", "—"])
        XCTAssertEqual(table.rows.map(\.firstToken).last, "—")
    }

    func test_table_hasNoCachedShareWithoutBothCountsOrWithoutInput() {
        let table = table([request(1, input: nil, cached: 10), request(2, input: 0, cached: 0), request(3, input: 100, cached: nil)])

        XCTAssertEqual(table.rows.map(\.cachedShare), [nil, nil, nil])
        XCTAssertEqual(table.rows.map(\.cached), ["—", "—", "—"])
    }

    func test_table_capsTheCachedShareAtTheInput() {
        XCTAssertEqual(table([request(1, input: 100, cached: 150)]).rows.map(\.cachedShare), [1])
    }

    func test_durations_areFormattedForTheLocale() throws {
        let locale = Locale(identifier: "de_DE")

        XCTAssertEqual(try bars(chart([request(1, duration: 1400)], locale: locale)).map(\.duration), ["1,4 s"])
        XCTAssertEqual(table([request(1, duration: 1400)], locale: locale).rows.map(\.duration), ["1,4 s"])
    }

    // MARK: - Helpers

    private func chart(_ requests: [Session.Request], locale: Locale = Locale(identifier: "en_GB")) -> TimingChartViewModel {
        TimingPresenter.chart(session: makeMeasuredSession(tokens: nil, requests: requests), locale: locale)
    }

    private func table(_ requests: [Session.Request], locale: Locale = Locale(identifier: "en_GB")) -> TimingTableViewModel {
        TimingPresenter.table(session: makeMeasuredSession(tokens: nil, requests: requests), locale: locale)
    }

    private func bars(_ chart: TimingChartViewModel, file: StaticString = #filePath, line: UInt = #line) throws -> [TimingChartViewModel.Bar] {
        guard case .bars(let bars) = chart.content else {
            XCTFail("No bars: \(chart.content)", file: file, line: line)
            throw CancellationError()
        }
        return bars
    }

    private func request(
        _ number: Int, duration: Double? = nil, firstToken: Double? = nil, input: Int? = nil, cached: Int? = nil, completed: Bool = true
    ) -> Session.Request {
        let start = Double(10 * number)
        let timing = duration == nil && firstToken == nil ? nil : Event.RequestTiming(durationMs: duration, ttftMs: firstToken)
        let usage = input == nil && cached == nil ? nil : Event.TokenUsage(input: input, cached: cached, exactness: .exact)
        return Session.Request(
            id: RequestID(rawValue: "r\(number)"), startedAt: start, completedAt: completed ? start + 5 : nil, usage: usage, timing: timing)
    }
}

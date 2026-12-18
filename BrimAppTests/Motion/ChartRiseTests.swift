import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class ChartRiseTests: XCTestCase {
    func test_show_raisesABarThatArrivesFromTheBaselineWithDataTimingAndTheBarsAlreadyShownStay() {
        let (sut, motion, time) = makeSUT()

        sut.show(["4"], updating: false, on: NSView(), with: motion)
        sut.show(["4", "5"], updating: true, on: NSView(), with: motion)

        XCTAssertEqual(sut.drawn("5"), BarRise.Drawn(height: 0, opacity: 1))
        XCTAssertEqual(sut.drawn("4"), BarRise.Drawn(height: 1, opacity: 1))
        time.advance(by: 0.1)
        XCTAssertGreaterThan(sut.drawn("5").height, 0)
        XCTAssertLessThan(sut.drawn("5").height, 1)
        time.advance(by: 1)
        XCTAssertEqual(sut.drawn("5"), BarRise.Drawn(height: 1, opacity: 1))
    }

    func test_show_withReduceMotionFadesABarThatArrivesInAtItsHeightWithLiveTiming() {
        let (sut, motion, time) = makeSUT(reduceMotion: true)

        sut.show(["4"], updating: false, on: NSView(), with: motion)
        sut.show(["4", "5"], updating: true, on: NSView(), with: motion)

        XCTAssertEqual(sut.drawn("5"), BarRise.Drawn(height: 1, opacity: 0))
        time.advance(by: 0.1)
        XCTAssertGreaterThan(sut.drawn("5").opacity, 0)
        XCTAssertLessThan(sut.drawn("5").opacity, 1)
        time.advance(by: 1)
        XCTAssertEqual(sut.drawn("5"), BarRise.Drawn(height: 1, opacity: 1))
    }

    func test_show_addingNoBarLeavesARisingOneRisingAndOneArrivingMeanwhileRisesBehindIt() {
        let (sut, motion, time) = makeSUT()
        sut.show(["3"], updating: false, on: NSView(), with: motion)
        sut.show(["3", "4"], updating: true, on: NSView(), with: motion)

        sut.show(["3", "4"], updating: true, on: NSView(), with: motion)
        XCTAssertEqual(sut.rising, ["4"])
        time.advance(by: 0.1)
        sut.show(["3", "4", "5"], updating: true, on: NSView(), with: motion)

        XCTAssertEqual(sut.rising, ["4", "5"])
        XCTAssertGreaterThan(sut.drawn("4").height, sut.drawn("5").height)
        XCTAssertLessThan(sut.drawn("4").height, 1)
    }

    func test_layerFrames_ofARisingBarKeepTheirProportionsScaledFromThePlotsFootWithTheGapsBetweenThem() {
        let column = NSRect(x: 0, y: 24, width: 20, height: 336)
        let heights = [0.1, 0.2, 0.3]

        let whole = ContextPlotView.layerFrames(heights: heights, in: column, rising: 1)
        let half = ContextPlotView.layerFrames(heights: heights, in: column, rising: 0.5)

        for (full, risen) in zip(whole, half) {
            XCTAssertEqual(risen.minY, column.minY + (full.minY - column.minY) / 2, accuracy: 0.001)
            XCTAssertEqual(risen.height, full.height / 2, accuracy: 0.001)
        }
    }

    func test_display_ofAnUpdateOfTheSessionShownRaisesTheBarsThatArrivedAProjectedSlotTurningIntoOne() {
        let sut = makeInspectorSUT()

        sut.display(content(requests: 3, view: .tokens))
        XCTAssertTrue(sut.tokens.rise.rising.isEmpty)

        sut.display(content(requests: 4, view: .tokens))
        XCTAssertEqual(sut.tokens.rise.rising, ["4"])
    }

    func test_display_raisesTheTimingChartsBarsToo() {
        let sut = makeInspectorSUT()
        sut.display(content(requests: 4, view: .timing))

        sut.display(content(requests: 5, view: .timing))

        XCTAssertEqual(sut.timingChart.rise.rising, ["5"])
    }

    func test_display_raisesNoBarAsTheViewChangesThoughOneArrivedMeanwhile() {
        let sut = makeInspectorSUT()
        sut.display(content(requests: 3, view: .tokens))
        sut.display(content(requests: 3, view: .timing))

        sut.display(content(requests: 4, view: .tokens))

        XCTAssertTrue(sut.tokens.rise.rising.isEmpty)
    }

    func test_display_raisesNoBarAsAnotherSessionWithMoreBarsIsShown() {
        let sut = makeInspectorSUT()
        sut.display(content(requests: 2, view: .tokens))

        sut.display(
            InspectorContentPresenter.map(
                session: PopoverSamples.aggregator([.recipeRemix]).sessionsByRecentActivity[0], view: .tokens, captureText: false, budget: .default,
                locale: Locale(identifier: "en_GB")))

        XCTAssertTrue(sut.tokens.rise.rising.isEmpty)
    }

    func test_display_raisesARequestThatOverflowedAsItsStripedSlot() {
        let sut = makeInspectorSUT()
        let overflowed = PopoverSamples.Sample.overflowed
        func content(_ overflow: Int?) -> InspectorContentViewModel {
            var sample = overflowed
            sample.overflow = overflow
            return InspectorContentPresenter.map(
                session: PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0], view: .tokens, captureText: false, budget: .default,
                locale: Locale(identifier: "en_GB"))
        }
        sut.display(content(nil))

        sut.display(content(overflowed.overflow))

        XCTAssertEqual(sut.tokens.rise.rising, ["4"])
    }

    func test_draw_ofBothChartsDrawsABarThatArrivedAsFarAsItHasRisen() throws {
        try assertBothChartsDrawABarThatArrivedAsFarAsItHasCome(reduceMotion: false)
    }

    func test_draw_ofBothChartsWithReduceMotionDrawsABarThatArrivedAsFarAsItHasFadedIn() throws {
        try assertBothChartsDrawABarThatArrivedAsFarAsItHasCome(reduceMotion: true)
    }

    // MARK: - Helpers

    private func makeSUT(reduceMotion: Bool = false, file: StaticString = #filePath, line: UInt = #line) -> (
        BarRise, MotionPlayer, ManualAnimationClock
    ) {
        let time = ManualAnimationClock()
        let sut = BarRise()
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, MotionPlayer(reduceMotion: { reduceMotion }, clock: time.clock), time)
    }

    private func makeInspectorSUT(file: StaticString = #filePath, line: UInt = #line) -> InspectorContentStack {
        let sut = InspectorContentStack()
        sut.motion = MotionPlayer(reduceMotion: { false }, clock: ManualAnimationClock().clock)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func assertBothChartsDrawABarThatArrivedAsFarAsItHasCome(
        reduceMotion: Bool, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let tokens = content(requests: 4, view: .tokens)
        let timing = content(requests: 4, view: .timing)
        guard case .tokens(let chart) = tokens.chart, case .plot(let plot) = chart.content,
            case .timing(let timingChart) = timing.chart, case .bars(let bars) = timingChart.content
        else {
            return XCTFail("Expected a plot and bars", file: file, line: line)
        }
        let (rise, motion, _) = makeSUT(reduceMotion: reduceMotion, file: file, line: line)
        let whole = [image(ContextPlotView(plot, rise: rise)), image(TimingBarsView(bars, title: "", rise: rise))]
        XCTAssertNotNil(whole[0], file: file, line: line)
        XCTAssertEqual(whole, [image(ContextPlotView(plot, rise: rise)), image(TimingBarsView(bars, title: "", rise: rise))], file: file, line: line)

        rise.show(Set((1...3).map(String.init)), updating: false, on: NSView(), with: motion)
        rise.show(Set((1...4).map(String.init)), updating: true, on: NSView(), with: motion)
        let arriving = [image(ContextPlotView(plot, rise: rise)), image(TimingBarsView(bars, title: "", rise: rise))]

        XCTAssertNotEqual(whole[0], arriving[0], file: file, line: line)
        XCTAssertNotEqual(whole[1], arriving[1], file: file, line: line)
    }

    private func image(_ view: NSView) -> Data? {
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 380)
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.tiffRepresentation
    }

    private func content(requests: Int, view: InspectorView) -> InspectorContentViewModel {
        let planner = PopoverSamples.Sample.tripPlanner
        let sample = PopoverSamples.Sample(
            device: planner.device, pid: planner.pid, process: planner.process, id: planner.id, startMinutesAgo: planner.startMinutesAgo,
            usage: Array(planner.usage.prefix(requests)))
        return InspectorContentPresenter.map(
            session: PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0], view: view, captureText: false, budget: .default,
            locale: Locale(identifier: "en_GB"))
    }
}

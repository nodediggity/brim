@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct ChartRiseTests {
    @Test("A bar that arrives rises from the baseline with data timing, and the bars already shown stay") func rises() async {
        let sut = BarRise()

        sut.show(["4"], updating: false, on: NSView(), with: MotionPlayer(reduceMotion: { false }))
        sut.show(["4", "5"], updating: true, on: NSView(), with: MotionPlayer(reduceMotion: { false }))

        #expect(sut.drawn("5").height < 0.05)
        #expect(sut.drawn("5").opacity == 1)
        #expect(sut.drawn("4") == BarRise.Drawn(height: 1, opacity: 1))
        #expect(await eventually { sut.drawn("5") == BarRise.Drawn(height: 1, opacity: 1) })
    }

    @Test("With Reduce Motion a bar that arrives fades in at its height with live timing") func fades() async {
        let sut = BarRise()

        sut.show(["4"], updating: false, on: NSView(), with: MotionPlayer(reduceMotion: { true }))
        sut.show(["4", "5"], updating: true, on: NSView(), with: MotionPlayer(reduceMotion: { true }))

        #expect(sut.drawn("5").height == 1)
        #expect(sut.drawn("5").opacity < 0.05)
        #expect(await eventually { sut.drawn("5") == BarRise.Drawn(height: 1, opacity: 1) })
    }

    @Test("A display adding no bar leaves a rising one rising, and one arriving meanwhile rises behind it") func carriesOn() async throws {
        let sut = BarRise()
        let motion = MotionPlayer(reduceMotion: { false })
        sut.show(["3"], updating: false, on: NSView(), with: motion)
        sut.show(["3", "4"], updating: true, on: NSView(), with: motion)

        sut.show(["3", "4"], updating: true, on: NSView(), with: motion)
        #expect(sut.rising == ["4"])
        try await Task.sleep(for: .milliseconds(100))
        sut.show(["3", "4", "5"], updating: true, on: NSView(), with: motion)

        #expect(sut.rising == ["4", "5"])
        #expect(sut.drawn("4").height > sut.drawn("5").height)
        #expect(sut.drawn("4").height < 1)
    }

    @Test("A rising bar's layers keep their proportions, scaled from the plot's foot with the gaps between them")
    func layers() {
        let column = NSRect(x: 0, y: 24, width: 20, height: 336)
        let heights = [0.1, 0.2, 0.3]

        let whole = ContextPlotView.layerFrames(heights: heights, in: column, rising: 1)
        let half = ContextPlotView.layerFrames(heights: heights, in: column, rising: 0.5)

        for (full, risen) in zip(whole, half) {
            #expect(abs(risen.minY - (column.minY + (full.minY - column.minY) / 2)) < 0.001)
            #expect(abs(risen.height - full.height / 2) < 0.001)
        }
    }

    @Test("An update of the session shown raises the bars that arrived, a projected slot turning into one")
    func tokens() {
        let sut = makeSUT()

        sut.display(content(requests: 3, view: .tokens))
        #expect(sut.tokens.rise.rising.isEmpty)

        sut.display(content(requests: 4, view: .tokens))
        #expect(sut.tokens.rise.rising == ["4"])
    }

    @Test("The timing chart's bars rise too") func timing() {
        let sut = makeSUT()
        sut.display(content(requests: 4, view: .timing))

        sut.display(content(requests: 5, view: .timing))

        #expect(sut.timingChart.rise.rising == ["5"])
    }

    @Test("No bar rises as the view changes, though one arrived meanwhile") func viewChange() {
        let sut = makeSUT()
        sut.display(content(requests: 3, view: .tokens))
        sut.display(content(requests: 3, view: .timing))

        sut.display(content(requests: 4, view: .tokens))

        #expect(sut.tokens.rise.rising.isEmpty)
    }

    @Test("No bar rises as another session, with more bars, is shown") func anotherSession() {
        let sut = makeSUT()
        sut.display(content(requests: 2, view: .tokens))

        sut.display(InspectorContentPresenter.map(
            session: PopoverSamples.aggregator([.recipeRemix]).sessionsByRecentActivity[0], view: .tokens, captureText: false, budget: .default,
            locale: Locale(identifier: "en_GB")))

        #expect(sut.tokens.rise.rising.isEmpty)
    }

    @Test("A request that overflowed rises as its striped slot") func failed() {
        let sut = makeSUT()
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

        #expect(sut.tokens.rise.rising == ["4"])
    }

    @Test("Both charts draw a bar that arrived as far as it has risen or faded in", arguments: [false, true])
    func draws(reduceMotion: Bool) throws {
        let tokens = content(requests: 4, view: .tokens)
        let timing = content(requests: 4, view: .timing)
        guard case let .tokens(chart) = tokens.chart, case let .plot(plot) = chart.content,
              case let .timing(timingChart) = timing.chart, case let .bars(bars) = timingChart.content else {
            Issue.record("Expected a plot and bars")
            return
        }
        let rise = BarRise()
        let whole = [image(ContextPlotView(plot, title: "", rise: rise)), image(TimingBarsView(bars, title: "", rise: rise))]
        #expect(whole[0] != nil)
        #expect(whole == [image(ContextPlotView(plot, title: "", rise: rise)), image(TimingBarsView(bars, title: "", rise: rise))])

        rise.show(Set((1...3).map(String.init)), updating: false, on: NSView(), with: MotionPlayer(reduceMotion: { reduceMotion }))
        rise.show(Set((1...4).map(String.init)), updating: true, on: NSView(), with: MotionPlayer(reduceMotion: { reduceMotion }))
        let arriving = [image(ContextPlotView(plot, title: "", rise: rise)), image(TimingBarsView(bars, title: "", rise: rise))]

        #expect(whole[0] != arriving[0])
        #expect(whole[1] != arriving[1])
    }

    // MARK: - Helpers

    private func image(_ view: NSView) -> Data? {
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 380)
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.tiffRepresentation
    }

    private func makeSUT() -> InspectorContentStack {
        let sut = InspectorContentStack()
        sut.motion = MotionPlayer(reduceMotion: { false })
        return sut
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

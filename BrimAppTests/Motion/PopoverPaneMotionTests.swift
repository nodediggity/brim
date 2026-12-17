import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct PopoverPaneMotionTests {
    @Test("Growing into a pane fades it in as the popover's own content, as a picture, fades out over it") func grow() throws {
        let sut = makeSUT()
        let before = sut.view.frame

        sut.display(inspector)

        #expect(timing(of: try #require(sut.inspectorBar.superview)) == Motion.expand.timing(reduceMotion: false))
        let picture = try #require(picture(in: sut))
        #expect(picture.frame.size == before.size)
        #expect(fadesOut(picture))
        #expect(timing(of: picture) == Motion.expand.timing(reduceMotion: false))
    }

    @Test("Going back to the popover's own size fades its content in as the pane, as a picture, fades out") func shrink() throws {
        let sut = makeSUT()
        sut.display(inspector)
        sut.view.layoutSubtreeIfNeeded()

        sut.display(nil)

        #expect(timing(of: sut.scrollView) == Motion.expand.timing(reduceMotion: false))
        #expect(fadesOut(try #require(picture(in: sut))))
    }

    @Test("A pane's picture goes once it has faded") func pictureRemoved() async {
        let sut = makeSUT()

        sut.display(inspector)

        #expect(await eventually { picture(in: sut) == nil })
    }

    @Test("Switching between the inspector and Compare fades the new pane in, the popover keeping its size") func switchPanes() async {
        let sut = makeSUT()
        sut.display(inspector)
        sut.view.layoutSubtreeIfNeeded()
        #expect(await eventually { picture(in: sut) == nil })

        sut.display(compare)

        #expect(timing(of: sut.compareBar) == Motion.layout.timing(reduceMotion: false))
        #expect(picture(in: sut) == nil)
    }

    @Test("A pane's update animates nothing") func update() async {
        let sut = makeSUT()
        sut.display(inspector)
        sut.view.layoutSubtreeIfNeeded()
        #expect(await eventually { picture(in: sut) == nil })
        sut.inspectorBar.layer?.removeAllAnimations()

        sut.display(inspector)

        #expect(sut.inspectorBar.layer?.animationKeys() ?? [] == [])
        #expect(picture(in: sut) == nil)
    }

    @Test("The inspector, closed and shown again, comes in as it is rather than moving from what it showed before") func reopened() {
        let sut = makeSUT()
        sut.display(inspector(requests: 3))
        sut.display(nil)

        sut.display(inspector(requests: 4))

        #expect(sut.inspectorContent.tokens.rise.rising.isEmpty)
        #expect(descendants(of: sut.inspectorContent).allSatisfy { $0.layer?.animationKeys()?.isEmpty ?? true })
        #expect(descendants(of: sut.inspectorBar).allSatisfy { $0.layer?.animationKeys()?.isEmpty ?? true })
    }

    // MARK: - Helpers

    private func inspector(requests: Int) -> PopoverPaneViewModel {
        let planner = PopoverSamples.Sample.tripPlanner
        let sample = PopoverSamples.Sample(
            device: planner.device, pid: planner.pid, process: planner.process, id: planner.id, startMinutesAgo: planner.startMinutesAgo,
            usage: Array(planner.usage.prefix(requests)))
        let session = PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
        let inputs = PopoverSamples.inputs(numbers: [:])
        return .inspector(
            InspectorPaneViewModel(
                header: InspectorHeaderPresenter.map(
                    session: session, number: 1, name: nil, simulators: inputs.simulators, host: inputs.host, budget: .default,
                    locale: locale, calendar: inputs.calendar),
                view: .tokens,
                content: InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale),
                canCompare: true))
    }

    private let locale = Locale(identifier: "en_US")

    private var inspector: PopoverPaneViewModel {
        let session = PopoverSamples.aggregator([.tripPlanner]).sessionsByRecentActivity[0]
        let inputs = PopoverSamples.inputs(numbers: [:])
        return .inspector(
            InspectorPaneViewModel(
                header: InspectorHeaderPresenter.map(
                    session: session, number: 1, name: nil, simulators: inputs.simulators, host: inputs.host, budget: .default,
                    locale: locale, calendar: inputs.calendar),
                view: .tokens,
                content: InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale),
                canCompare: true))
    }

    private var compare: PopoverPaneViewModel {
        .compare(
            ComparePaneViewModel(
                bar: CompareContentPresenter.bar(backTo: .sessions, locale: locale), content: PopoverSamples.compareContent(locale: locale)))
    }

    private func makeSUT() -> PopoverViewController {
        let sut = PopoverViewController()
        sut.motion = MotionPlayer(reduceMotion: { false })
        sut.content.display(.live(.overview(PopoverSamples.overview()), endedToday: nil))
        sut.view.layoutSubtreeIfNeeded()
        sut.view.setFrameSize(sut.view.fittingSize)
        return sut
    }

    private func picture(in sut: PopoverViewController) -> NSView? {
        sut.view.subviews.first { !(sut.view as? NSStackView ?? NSStackView()).arrangedSubviews.contains($0) }
    }

    private func fadesOut(_ view: NSView) -> Bool {
        (view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)?.toValue as? Double == 0
    }

    private func timing(of view: NSView) -> Motion.Timing? {
        switch view.layer?.animation(forKey: MotionPlayer.opacityKey) {
        case let spring as CASpringAnimation: Motion.Timing(.spring, (spring.perceptualDuration * 1_000).rounded() / 1_000)
        case let eased as CABasicAnimation:
            Motion.Timing(eased.timingFunction == CAMediaTimingFunction(name: .easeOut) ? .easeOut : .easeInOut, eased.duration)
        default: nil
        }
    }
}

import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PopoverPaneMotionTests: XCTestCase {
    func test_display_growingIntoAPaneFadesItInAsThePopoversOwnContentAsAPictureFadesOutOverIt() throws {
        let (sut, _) = makeSUT()
        let before = sut.view.frame

        sut.display(inspector)

        XCTAssertEqual(timing(of: try XCTUnwrap(sut.inspectorBar.superview)), Motion.expand.timing(reduceMotion: false))
        let picture = try XCTUnwrap(picture(in: sut))
        XCTAssertEqual(picture.frame.size, before.size)
        XCTAssertTrue(fadesOut(picture))
        XCTAssertEqual(timing(of: picture), Motion.expand.timing(reduceMotion: false))
    }

    func test_display_goingBackToThePopoversOwnSizeFadesItsContentInAsThePaneAsAPictureFadesOut() throws {
        let (sut, _) = makeSUT()
        sut.display(inspector)
        sut.view.layoutSubtreeIfNeeded()

        sut.display(nil)

        XCTAssertEqual(timing(of: sut.scrollView), Motion.expand.timing(reduceMotion: false))
        XCTAssertTrue(fadesOut(try XCTUnwrap(picture(in: sut))))
    }

    func test_display_removesAPanesPictureOnceItHasFaded() throws {
        let (sut, time) = makeSUT()

        sut.display(inspector)

        let fading = try XCTUnwrap(picture(in: sut)?.layer?.animation(forKey: MotionPlayer.opacityKey)?.duration)
        time.advance(by: fading - 0.01)
        XCTAssertNotNil(picture(in: sut))
        time.advance(by: 0.02)
        XCTAssertNil(picture(in: sut))
    }

    func test_display_switchingBetweenTheInspectorAndCompareFadesTheNewPaneInThePopoverKeepingItsSize() {
        let (sut, time) = makeSUT()
        sut.display(inspector)
        sut.view.layoutSubtreeIfNeeded()
        time.advance(by: 1)
        XCTAssertNil(picture(in: sut))

        sut.display(compare)

        XCTAssertEqual(timing(of: sut.compareBar), Motion.layout.timing(reduceMotion: false))
        XCTAssertNil(picture(in: sut))
    }

    func test_display_ofAPanesUpdateAnimatesNothing() {
        let (sut, time) = makeSUT()
        sut.display(inspector)
        sut.view.layoutSubtreeIfNeeded()
        time.advance(by: 1)
        XCTAssertNil(picture(in: sut))
        sut.inspectorBar.layer?.removeAllAnimations()

        sut.display(inspector)

        XCTAssertEqual(sut.inspectorBar.layer?.animationKeys() ?? [], [])
        XCTAssertNil(picture(in: sut))
    }

    func test_display_ofTheInspectorClosedAndShownAgainBringsItInAsItIsRatherThanMovingFromWhatItShowedBefore() {
        let (sut, _) = makeSUT()
        sut.display(inspector(requests: 3))
        sut.display(nil)

        sut.display(inspector(requests: 4))

        XCTAssertTrue(sut.inspectorContent.tokens.rise.rising.isEmpty)
        XCTAssertTrue(descendants(of: sut.inspectorContent).allSatisfy { $0.layer?.animationKeys()?.isEmpty ?? true })
        XCTAssertTrue(descendants(of: sut.inspectorBar).allSatisfy { $0.layer?.animationKeys()?.isEmpty ?? true })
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

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (PopoverViewController, ManualAnimationClock) {
        let time = ManualAnimationClock()
        let sut = PopoverViewController()
        let motion = MotionPlayer(reduceMotion: { false }, clock: time.clock)
        sut.motion = motion
        sut.content.motion = motion
        sut.inspectorBar.motion = motion
        sut.inspectorContent.motion = motion
        sut.content.display(.live(.overview(PopoverSamples.overview()), endedToday: nil))
        sut.view.layoutSubtreeIfNeeded()
        sut.view.setFrameSize(sut.view.fittingSize)
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, time)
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

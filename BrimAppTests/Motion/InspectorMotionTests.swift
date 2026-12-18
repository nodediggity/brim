import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

/// What moves in the inspector's cards and bar as the session shown updates.
@MainActor
final class InspectorMotionTests: XCTestCase {
    func test_display_ofAnUpdateOfTheSessionShownFadesInItsNewConversationAndTimingRowsAndRollsTheContextUsed() throws {
        let sut = makeSUT()
        sut.display(content(requests: 3))
        let before = Set(keys(in: sut))

        sut.display(content(requests: 4))

        let fading = descendants(of: sut).compactMap { $0 as? any ShownElement }
            .filter { $0.layer?.animation(forKey: MotionPlayer.opacityKey) != nil }.compactMap(\.elementKey)
        // The total rolls, which fades it in too.
        XCTAssertEqual(Set(fading), Set(keys(in: sut)).subtracting(before).union(["conversation-total"]))
        XCTAssertTrue(fading.contains("conversation Prompt 4"))
        XCTAssertTrue((0...4).allSatisfy { fading.contains("timing-row 4 \($0)") })
        let total = try XCTUnwrap(descendants(of: sut).first { ($0 as? any ShownElement)?.elementKey == "conversation-total" })
        XCTAssertEqual(total.superview?.subviews.contains { $0 is NSTextField && $0 !== total }, true)
    }

    func test_display_switchingTokensAndTimingCrossFadesTheContentWithLayoutTimingAndUpdatingOrShowingAnotherSessionDoesnt() throws {
        let sut = makeSUT()
        sut.display(content(requests: 3))
        XCTAssertNil(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey))

        sut.display(content(requests: 3, view: .timing))

        let fade = try XCTUnwrap(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey) as? CATransition)
        XCTAssertEqual(fade.duration, 0.3)
        sut.layer?.removeAllAnimations()
        sut.display(content(requests: 4, view: .timing))
        sut.display(
            InspectorContentPresenter.map(
                session: PopoverSamples.aggregator([.recipeRemix]).sessionsByRecentActivity[0], view: .tokens, captureText: false, budget: .default,
                locale: locale))
        XCTAssertNil(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey))
    }

    func test_display_ofAnotherSessionBringsItsCardsInWithoutFadingOrRolling() {
        let sut = makeSUT()
        sut.display(content(requests: 2))

        sut.display(
            InspectorContentPresenter.map(
                session: PopoverSamples.aggregator([.recipeRemix]).sessionsByRecentActivity[0], view: .tokens, captureText: false, budget: .default,
                locale: locale))

        XCTAssertTrue(descendants(of: sut).allSatisfy { $0.layer?.animationKeys()?.isEmpty ?? true })
    }

    func test_barDisplay_rollsTheCountsAsTheSessionShownUpdatesAndNotAsAnotherIsShown() {
        let sut = InspectorBarView()
        sut.motion = makeMotion()
        trackForMemoryLeaks(sut)
        sut.display(pane(requests: 3))

        sut.display(pane(requests: 4))
        XCTAssertTrue(rolled(in: sut))

        let other = PopoverSamples.aggregator([.recipeRemix]).sessionsByRecentActivity[0]
        let inputs = PopoverSamples.inputs(numbers: [:])
        sut.display(
            InspectorPaneViewModel(
                header: InspectorHeaderPresenter.map(
                    session: other, number: 1, name: nil, simulators: inputs.simulators, host: inputs.host, budget: .default,
                    locale: inputs.locale, calendar: inputs.calendar),
                content: InspectorContentPresenter.map(session: other, view: .tokens, captureText: false, budget: .default, locale: locale),
                canCompare: true))
        XCTAssertFalse(rolled(in: sut))
    }

    func test_windowDisplay_rollsTheCountsAsTheSessionShownUpdatesWhileItsOnScreen() {
        let sut = InspectorWindowController()
        sut.motion = makeMotion()
        sut.display(.session(pane(requests: 3)))

        sut.display(.session(pane(requests: 4)))

        XCTAssertTrue(rolled(in: sut.fill))
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_GB")
    private let planner = session(requests: 1)

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> InspectorContentStack {
        let sut = InspectorContentStack()
        sut.motion = makeMotion()
        sut.frame = NSRect(x: 0, y: 0, width: 900, height: 700)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    /// On a clock only the test moves, in a window taken to be on screen.
    private func makeMotion() -> MotionPlayer {
        MotionPlayer(reduceMotion: { false }, windowIsShown: { _ in true }, clock: ManualAnimationClock().clock)
    }

    private func content(requests: Int, view: InspectorView = .tokens) -> InspectorContentViewModel {
        InspectorContentPresenter.map(session: Self.session(requests: requests), view: view, captureText: false, budget: .default, locale: locale)
    }

    private func pane(requests: Int) -> InspectorPaneViewModel {
        InspectorPaneViewModel(header: header(requests: requests), content: content(requests: requests), canCompare: true)
    }

    private func header(requests: Int) -> InspectorHeaderViewModel {
        let inputs = PopoverSamples.inputs(numbers: [:])
        return InspectorHeaderPresenter.map(
            session: Self.session(requests: requests), number: 1, name: nil, simulators: inputs.simulators, host: inputs.host, budget: .default,
            locale: inputs.locale, calendar: inputs.calendar)
    }

    private static func session(requests: Int) -> Session {
        let planner = PopoverSamples.Sample.tripPlanner
        let sample = PopoverSamples.Sample(
            device: planner.device, pid: planner.pid, process: planner.process, id: planner.id, startMinutesAgo: planner.startMinutesAgo,
            usage: Array(planner.usage.prefix(requests)))
        return PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
    }

    private func keys(in view: NSView) -> [String] {
        descendants(of: view).compactMap { ($0 as? any ShownElement)?.elementKey }
    }

    /// Whether the fill's counts left a copy of their old text rolling away.
    private func rolled(in view: NSView) -> Bool {
        descendants(of: view).contains { view in
            (view as? any ShownElement)?.elementKey == "inspector-fill"
                && view.superview?.subviews.contains { $0 is NSTextField && !($0 is RollingNumberLabel) && $0 !== view } == true
        }
    }
}

import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PopoverContentMotionTests: XCTestCase {
    func test_display_goingDeeperSlidesTheNewScreenInFromTheTrailingSideAndTheOldOneAsAPictureOutToTheLeadingSide() throws {
        let (sut, _) = makeSUT()
        sut.display(overview)

        sut.display(session)

        XCTAssertEqual(sut.arrangedSubviews.map { offset(entering: $0) }, [14, 14])
        let picture = try XCTUnwrap(picture(in: sut))
        XCTAssertEqual(offset(leaving: picture), -14)
        XCTAssertEqual(picture.frame, sut.bounds)
        XCTAssertFalse(picture.isAccessibilityElement())
        XCTAssertEqual(timing(of: picture), Motion.layout.timing(reduceMotion: false))
    }

    func test_setFrameSize_keepsTheOldScreensPictureAtTheTopAsTheNewScreenSetsTheContentsHeight() throws {
        let (sut, _) = makeSUT()
        sut.display(overview)
        sut.display(session)
        let picture = try XCTUnwrap(picture(in: sut))

        sut.setFrameSize(NSSize(width: 340, height: 600))

        XCTAssertEqual(picture.frame.size, NSSize(width: 340, height: 400))
        XCTAssertTrue(sut.isFlipped ? picture.frame.minY == 0 : picture.frame.maxY == 600)
    }

    func test_display_goingBackSlidesTheNewScreenInFromTheLeadingSideAndTheOldOneOutToTheTrailingSide() throws {
        let (sut, _) = makeSUT()
        sut.display(session)

        sut.display(overview)

        XCTAssertEqual(sut.arrangedSubviews.map { offset(entering: $0) }, [-14])
        XCTAssertEqual(offset(leaving: try XCTUnwrap(picture(in: sut))), 14)
    }

    func test_display_removesTheOldScreensPictureOnceItHasLeft() throws {
        let (sut, time) = makeSUT()
        sut.display(overview)
        sut.display(session)
        let leaving = try XCTUnwrap(picture(in: sut)?.layer?.animation(forKey: MotionPlayer.opacityKey)?.duration)

        time.advance(by: leaving - 0.01)
        XCTAssertNotNil(picture(in: sut))
        time.advance(by: 0.02)
        XCTAssertNil(picture(in: sut))
    }

    func test_display_ofAnUpdateDuringASlideCarriesItsViewsOnThroughWhatsLeftOfIt() throws {
        let (sut, time) = makeSUT()
        sut.display(overview)
        sut.display(session)
        time.advance(by: 0.1)

        let before = CACurrentMediaTime()
        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")))
        let after = CACurrentMediaTime()

        for view in sut.arrangedSubviews {
            let layer = try XCTUnwrap(view.layer)
            let move = try XCTUnwrap(layer.animation(forKey: MotionPlayer.offsetKey))
            XCTAssertEqual(offset(entering: view), 14)
            // Begun 0.1 s back in Core Animation's time, which runs on while the update is made.
            XCTAssertGreaterThanOrEqual(move.beginTime, layer.convertTime(before, from: nil) - 0.1 - 1e-9)
            XCTAssertLessThanOrEqual(move.beginTime, layer.convertTime(after, from: nil) - 0.1 + 1e-9)
            XCTAssertEqual(layer.animation(forKey: MotionPlayer.opacityKey)?.beginTime, move.beginTime)
        }
    }

    func test_display_ofAnUpdateOnceTheSlideIsOverAnimatesNothing() {
        let (sut, time) = makeSUT()
        sut.display(overview)
        sut.display(session)
        time.advance(by: 1)

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")))

        XCTAssertTrue(sut.arrangedSubviews.allSatisfy { $0.layer?.animationKeys() ?? [] == [] })
    }

    func test_display_ofAnUpdateOfTheSameScreenFadesInWhatItAddsAndLeavesWhatItKept() throws {
        let (sut, _) = makeSUT()
        sut.display(.live(.overview(PopoverSamples.overview(sessions: 2)), endedToday: nil))
        let keptKeys = Set(rows(in: sut).map(\.key))

        sut.display(.live(.overview(PopoverSamples.overview(sessions: 3)), endedToday: nil))

        let (kept, new) = (rows(in: sut).filter { keptKeys.contains($0.key) }, rows(in: sut).filter { !keptKeys.contains($0.key) })
        XCTAssertEqual(kept.count, 2)
        XCTAssertTrue(kept.allSatisfy { fade(of: $0, in: sut) == nil })
        let newRow = try XCTUnwrap(new.first)
        let fade = try XCTUnwrap(fade(of: newRow, in: sut))
        XCTAssertEqual(fade.duration, 0.2)
    }

    func test_display_ofANewAppFadesItInAsAWholeCardAndRollsTheSessionsCountUp() throws {
        let (sut, _) = makeSUT()
        sut.display(.live(.overview(PopoverSamples.overview(sessions: 2)), endedToday: nil))
        let before = Set(descendants(of: sut).compactMap { ($0 as? any ShownElement)?.elementKey })

        sut.display(.live(.overview(PopoverSamples.overview(sessions: 3)), endedToday: nil))

        let new = descendants(of: sut).compactMap { $0 as? any ShownElement }.filter { $0.elementKey.map { !before.contains($0) } ?? false }
        let card = try XCTUnwrap(new.first { $0.elementKey?.hasPrefix("app ") == true })
        XCTAssertNotNil(card.layer?.animation(forKey: MotionPlayer.opacityKey))
        XCTAssertEqual(new.filter { $0.layer?.animation(forKey: MotionPlayer.opacityKey) != nil }.count, 1)
        let count = try XCTUnwrap(descendants(of: sut).first { ($0 as? any ShownElement)?.elementKey == "tile-number 0" })
        XCTAssertEqual(count.superview?.subviews.contains { ($0 as? NSTextField)?.stringValue == "2" && $0 !== count }, true)
    }

    func test_display_startingToRenameFadesTheFieldInWithLayoutTimingInTheTitlesPlaceAndEndingItFadesTheTitleBack() throws {
        let (sut, _) = makeSUT()
        sut.display(session)

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, renaming: true)))

        let field = try XCTUnwrap(descendants(of: sut).first { $0 is RenameField })
        let fade = try XCTUnwrap(field.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
        XCTAssertEqual((fade.perceptualDuration * 1_000).rounded(), 300)
        XCTAssertNil(field.layer?.animation(forKey: MotionPlayer.offsetKey))

        sut.display(session)

        let title = try XCTUnwrap(descendants(of: sut).first { ($0 as? any ShownElement)?.elementKey == "session-title" })
        XCTAssertNotNil(title.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
    }

    func test_display_navigatingFadesNothingInInsideTheArrivingScreenWhichSlidesAsAWhole() {
        let (sut, _) = makeSUT()
        sut.display(.ended(back: "All sessions", groups: [], emptyText: nil))

        sut.display(overview)

        XCTAssertTrue(
            rows(in: sut).allSatisfy { row in
                sequence(first: row, next: \.superview).prefix { !sut.arrangedSubviews.contains($0) }.allSatisfy {
                    $0.layer?.animation(forKey: MotionPlayer.opacityKey) == nil
                }
            })
    }

    func test_display_withReduceMotionOnlyCrossFadesTheScreens() throws {
        let (sut, _) = makeSUT(reduceMotion: true)
        sut.display(overview)

        sut.display(session)

        for view in sut.arrangedSubviews {
            XCTAssertNil(view.layer?.animation(forKey: MotionPlayer.offsetKey))
            XCTAssertEqual(timing(of: view), Motion.layout.timing(reduceMotion: true))
        }
        let picture = try XCTUnwrap(picture(in: sut))
        XCTAssertNil(picture.layer?.animation(forKey: MotionPlayer.offsetKey))
        XCTAssertNotNil(picture.layer?.animation(forKey: MotionPlayer.opacityKey))
    }

    func test_display_ofAChangeOfTheLiveScreensFormSwapsTheOldGoingAtOnceAndTheNewFadingIn() {
        let (sut, _) = makeSUT()
        sut.display(.live(.empty(cards()), endedToday: nil))

        sut.display(overview)

        XCTAssertNil(picture(in: sut))
        XCTAssertEqual(sut.arrangedSubviews.map { timing(of: $0) }, [Motion.live.timing(reduceMotion: false)])
        XCTAssertTrue(sut.arrangedSubviews.allSatisfy { $0.layer?.animation(forKey: MotionPlayer.offsetKey) == nil })
    }

    func test_display_ofAnUpdateOfTheSameScreenAndOfTheFirstScreenShownDoesntAnimate() {
        let (sut, _) = makeSUT()
        sut.display(overview)
        XCTAssertTrue(sut.arrangedSubviews.allSatisfy { $0.layer?.animationKeys() ?? [] == [] })

        sut.display(.live(.overview(PopoverSamples.overview(sessions: 2)), endedToday: nil))

        XCTAssertNil(picture(in: sut))
        XCTAssertTrue(sut.arrangedSubviews.allSatisfy { $0.layer?.animationKeys() ?? [] == [] })
    }

    // MARK: - Helpers

    private let overview = PopoverContentViewModel.live(.overview(PopoverSamples.overview()), endedToday: nil)
    private let session = PopoverContentViewModel.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner))

    private func makeSUT(
        reduceMotion: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) -> (PopoverContentStack, ManualAnimationClock) {
        let time = ManualAnimationClock()
        let sut = PopoverContentStack()
        sut.motion = MotionPlayer(reduceMotion: { reduceMotion }, clock: time.clock)
        sut.frame = NSRect(x: 0, y: 0, width: 340, height: 400)
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, time)
    }

    /// The fade of `view`, or of what holds it, below the stack.
    private func fade(of view: NSView, in sut: PopoverContentStack) -> CAAnimation? {
        sequence(first: view, next: \.superview).prefix { $0 !== sut }.lazy.compactMap { $0.layer?.animation(forKey: MotionPlayer.opacityKey) }.first
    }

    private func rows(in sut: PopoverContentStack) -> [SessionListRowView] {
        descendants(of: sut).compactMap { $0 as? SessionListRowView }
    }

    private func picture(in sut: PopoverContentStack) -> NSView? {
        sut.subviews.first { !sut.arrangedSubviews.contains($0) }
    }

    private func offset(entering view: NSView) -> CGFloat? {
        ((view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)?.fromValue as? NSValue)?.sizeValue.width
    }

    private func offset(leaving view: NSView) -> CGFloat? {
        ((view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)?.toValue as? NSValue)?.sizeValue.width
    }

    private func timing(of view: NSView) -> Motion.Timing? {
        switch view.layer?.animation(forKey: MotionPlayer.opacityKey) {
        case let spring as CASpringAnimation: Motion.Timing(.spring, spring.perceptualDuration)
        case let eased as CABasicAnimation:
            Motion.Timing(eased.timingFunction == CAMediaTimingFunction(name: .easeOut) ? .easeOut : .easeInOut, eased.duration)
        default: nil
        }
    }
}

import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class MotionPlayerTests: XCTestCase {
    func test_playAppear_fadesInAndMovesFromItsOffsetOnTheCategorysSpring() throws {
        let view = NSView()

        makeSUT().play(.appear(from: MotionPlayer.Offset(x: 14, y: 0)), on: view, as: .layout)

        let opacity = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
        XCTAssertEqual(opacity.keyPath, "opacity")
        XCTAssertEqual(opacity.fromValue as? Double, 0)
        XCTAssertEqual(opacity.toValue as? Double, 1)
        XCTAssertEqual(opacity.perceptualDuration, 0.3)
        XCTAssertEqual(opacity.bounce, 0)
        XCTAssertEqual(opacity.duration, opacity.settlingDuration)
        let offset = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CASpringAnimation)
        XCTAssertEqual(offset.keyPath, "transform.translation")
        XCTAssertEqual(offset.fromValue as? NSValue, NSValue(size: CGSize(width: 14, height: 0)))
        XCTAssertEqual(offset.toValue as? NSValue, NSValue(size: .zero))
        XCTAssertEqual(offset.perceptualDuration, 0.3)
        XCTAssertEqual(view.layer?.opacity, 1)
    }

    func test_playDisappear_fadesOutAndMovesToItsOffsetAnOffsetAboveMovingUp() throws {
        let view = NSView()

        makeSUT().play(.disappear(to: MotionPlayer.Offset(x: 0, y: 6)), on: view, as: .layout)

        let opacity = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        XCTAssertEqual(opacity.fromValue as? Double, 1)
        XCTAssertEqual(opacity.toValue as? Double, 0)
        let offset = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        XCTAssertEqual(offset.fromValue as? NSValue, NSValue(size: .zero))
        XCTAssertEqual(offset.toValue as? NSValue, NSValue(size: CGSize(width: 0, height: 6)))
        XCTAssertEqual(view.layer?.opacity, 0)
    }

    func test_playAppear_inAFlippedSuperviewTakesAnOffsetAboveAsANegativeY() throws {
        let superview = FlippedView()
        let view = NSView()
        superview.addSubview(view)

        makeSUT().play(.appear(from: MotionPlayer.Offset(x: 0, y: 6)), on: view, as: .layout)

        let offset = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        XCTAssertEqual(offset.fromValue as? NSValue, NSValue(size: CGSize(width: 0, height: -6)))
    }

    func test_playAppear_forAnEasedCategoryFadesOnItsCurveForItsDuration() throws {
        let view = NSView()

        makeSUT().play(.appear(from: nil), on: view, as: .live)

        let opacity = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        XCTAssertFalse(opacity is CASpringAnimation)
        XCTAssertEqual(opacity.duration, 0.2)
        XCTAssertEqual(opacity.timingFunction, CAMediaTimingFunction(name: .easeOut))
        XCTAssertNil(view.layer?.animation(forKey: MotionPlayer.offsetKey))
    }

    func test_playAppear_withReduceMotionDropsMovementToAFadeOnTheShorterCurve() throws {
        let view = NSView()

        makeSUT(reduceMotion: true).play(.appear(from: MotionPlayer.Offset(x: 14, y: 0)), on: view, as: .layout)

        let opacity = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        XCTAssertFalse(opacity is CASpringAnimation)
        XCTAssertEqual(opacity.duration, 0.15)
        XCTAssertEqual(opacity.timingFunction, CAMediaTimingFunction(name: .easeInEaseOut))
        XCTAssertNil(view.layer?.animation(forKey: MotionPlayer.offsetKey))
    }

    func test_crossFade_blendsWhatTheViewDrawsIntoWhatItDrawsNextOnTheCategorysCurve() throws {
        let view = NSView()

        makeSUT().crossFade(view, as: .hover)

        let fade = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.crossFadeKey) as? CATransition)
        XCTAssertEqual(fade.type, .fade)
        XCTAssertEqual(fade.duration, 0.12)
        XCTAssertEqual(fade.timingFunction, CAMediaTimingFunction(name: .easeOut))
    }

    func test_playAppear_rightToLeftTakesTheTrailingSideAsTheLeft() throws {
        let view = NSView()
        view.userInterfaceLayoutDirection = .rightToLeft

        makeSUT().play(.appear(from: .init(x: 14, y: 0)), on: view, as: .layout)

        let move = try XCTUnwrap(view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        XCTAssertEqual(move.fromValue as? NSValue, NSValue(size: CGSize(width: -14, height: 0)))
    }

    func test_animates_whereItsKindHasATimingNowAndTheViewIsntInAHiddenWindow() {
        let view = NSView()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 10, height: 10), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false

        XCTAssertTrue(makeSUT().animates(view, as: .layout))
        XCTAssertFalse(makeSUT(reduceMotion: true).animates(view, as: .data))
        window.contentView?.addSubview(view)
        XCTAssertFalse(makeSUT().animates(view, as: .layout))
    }

    func test_play_inAHiddenWindowTakesItsEndStateAtOnceAsItsShownAtRest() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let view = NSView()
        window.contentView?.addSubview(view)
        let sut = makeSUT()
        var completed = 0

        sut.play(.disappear(to: nil), on: view, as: .layout) { completed += 1 }
        sut.crossFade(view, as: .hover)

        XCTAssertEqual(view.layer?.animationKeys() ?? [], [])
        XCTAssertEqual(view.layer?.opacity, 0)
        XCTAssertEqual(completed, 1)
    }

    func test_play_whatShouldntAnimateTakesItsEndStateAtOnceAndCompletes() {
        let view = NSView()
        var completed = 0

        makeSUT(reduceMotion: true).play(.disappear(to: nil), on: view, as: .data) { completed += 1 }

        XCTAssertEqual(view.layer?.animationKeys() ?? [], [])
        XCTAssertEqual(view.layer?.opacity, 0)
        XCTAssertEqual(completed, 1)
    }

    // MARK: - Helpers

    /// On a clock only the test moves, so nothing it plays waits on real time.
    private func makeSUT(reduceMotion: Bool = false) -> MotionPlayer {
        MotionPlayer(reduceMotion: { reduceMotion }, clock: ManualAnimationClock().clock)
    }
}

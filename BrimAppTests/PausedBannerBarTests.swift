import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PausedBannerBarTests: XCTestCase {
    func test_display_hidesTheBannerUntilThereIsOneAndAgainAtOnceWhenThereIsNoneSoWhatsBelowIsMeasuredWithoutIt() {
        let sut = PausedBannerBar()
        XCTAssertTrue(sut.isHidden)

        sut.display(banner)
        XCTAssertFalse(sut.isHidden)
        XCTAssertEqual(sut.text.stringValue, "Paused since 4:32")
        XCTAssertEqual(sut.resume.title, "Resume")

        sut.display(nil)
        XCTAssertTrue(sut.isHidden)
    }

    func test_display_settlesTheShownBannerDownFrom6PointsAbove() throws {
        let sut = PausedBannerBar()
        sut.motion = MotionPlayer(reduceMotion: { false })

        sut.display(banner)

        let move = try XCTUnwrap(sut.layer?.animation(forKey: MotionPlayer.offsetKey) as? CASpringAnimation)
        XCTAssertEqual(move.fromValue as? NSValue, NSValue(size: CGSize(width: 0, height: 6)))
        XCTAssertEqual((move.perceptualDuration * 1_000).rounded(), 300)
    }

    func test_displayNone_fadesAPictureOfTheBannerOutMoving6PointsUpWhereItWasThenRemovesIt() throws {
        let (sut, window, time) = makeShownSUT()
        defer { window.close() }
        sut.display(banner)

        sut.display(nil)

        XCTAssertTrue(sut.isHidden)
        let picture = try XCTUnwrap(sut.superview?.subviews.last as? NSImageView)
        XCTAssertFalse(picture === sut)
        XCTAssertEqual(picture.frame, sut.frame)
        let move = try XCTUnwrap(picture.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        XCTAssertEqual(move.toValue as? NSValue, NSValue(size: CGSize(width: 0, height: -6)))
        XCTAssertEqual((picture.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)?.toValue as? Double, 0)
        time.advance(by: 1)
        XCTAssertNil(picture.superview, "Expected the picture removed once its exit has played")
    }

    func test_display_whileTheBannerLeavesKeepsItShown() {
        let time = ManualAnimationClock()
        let sut = PausedBannerBar()
        sut.motion = MotionPlayer(reduceMotion: { false }, clock: time.clock)
        sut.display(banner)
        sut.display(nil)

        sut.display(banner)

        time.advance(by: 1)
        XCTAssertFalse(sut.isHidden)
        XCTAssertEqual(sut.layer?.opacity, 1)
    }

    func test_displayANewText_animatesNothing() {
        let sut = PausedBannerBar()
        sut.display(banner)
        sut.layer?.removeAllAnimations()

        sut.display(PausedBannerViewModel(text: "Paused since 4:33", resumeTitle: "Resume"))

        XCTAssertEqual(sut.layer?.animationKeys() ?? [], [])
    }

    func test_resume_asksToResume() {
        let sut = PausedBannerBar()
        var resumes = 0
        sut.onResume = { resumes += 1 }
        sut.display(banner)

        sut.resume.performClick(nil)

        XCTAssertEqual(resumes, 1)
    }

    // MARK: - Helpers

    /// In a flipped container, as in the popover, in a window taken to be on screen, where the banner's exit plays on a
    /// clock the test moves.
    private func makeShownSUT() -> (PausedBannerBar, NSWindow, ManualAnimationClock) {
        let time = ManualAnimationClock()
        let sut = PausedBannerBar()
        sut.motion = MotionPlayer(reduceMotion: { false }, clock: time.clock)
        let container = FlippedView(frame: CGRect(x: 0, y: 0, width: 360, height: 100))
        sut.frame = CGRect(x: 10, y: 4, width: 340, height: 44)
        container.addSubview(sut)
        let window = ShownTestWindow(contentRect: container.frame)
        window.contentView = container
        return (sut, window, time)
    }

    private let banner = PausedBannerViewModel(text: "Paused since 4:32", resumeTitle: "Resume")
}

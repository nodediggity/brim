import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct PausedBannerBarTests {
    @Test("The banner is hidden until there is one, and again at once when there is none, so what's below is measured without it") func hidden() {
        let sut = PausedBannerBar()
        #expect(sut.isHidden)

        sut.display(banner)
        #expect(!sut.isHidden)
        #expect(sut.text.stringValue == "Paused since 4:32")
        #expect(sut.resume.title == "Resume")

        sut.display(nil)
        #expect(sut.isHidden)
    }

    @Test("Shown, the banner settles down from 6 pt above") func reveals() throws {
        let sut = PausedBannerBar()
        sut.motion = MotionPlayer(reduceMotion: { false })

        sut.display(banner)

        let move = try #require(sut.layer?.animation(forKey: MotionPlayer.offsetKey) as? CASpringAnimation)
        #expect(move.fromValue as? NSValue == NSValue(size: CGSize(width: 0, height: 6)))
        #expect((move.perceptualDuration * 1_000).rounded() == 300)
    }

    @Test("Gone, a picture of the banner fades out moving 6 pt up where it was, then goes") func leaves() async throws {
        let (sut, window) = makeShownSUT()
        defer { window.close() }
        sut.motion = MotionPlayer(reduceMotion: { false })
        sut.display(banner)

        sut.display(nil)

        #expect(sut.isHidden)
        let picture = try #require(sut.superview?.subviews.last as? NSImageView)
        #expect(picture !== sut)
        #expect(picture.frame == sut.frame)
        let move = try #require(picture.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        #expect(move.toValue as? NSValue == NSValue(size: CGSize(width: 0, height: -6)))
        #expect((picture.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)?.toValue as? Double == 0)
        #expect(await eventually { picture.superview == nil })
    }

    @Test("Shown again as it leaves, the banner stays") func backAsItLeaves() async throws {
        let sut = PausedBannerBar()
        sut.display(banner)
        sut.display(nil)

        sut.display(banner)

        try await Task.sleep(for: .milliseconds(800))
        #expect(!sut.isHidden)
        #expect(sut.layer?.opacity == 1)
    }

    @Test("A new text animates nothing") func newText() {
        let sut = PausedBannerBar()
        sut.display(banner)
        sut.layer?.removeAllAnimations()

        sut.display(PausedBannerViewModel(text: "Paused since 4:33", resumeTitle: "Resume"))

        #expect(sut.layer?.animationKeys() ?? [] == [])
    }

    @Test("Resume asks to resume") func resume() {
        let sut = PausedBannerBar()
        var resumes = 0
        sut.onResume = { resumes += 1 }
        sut.display(banner)

        sut.resume.performClick(nil)

        #expect(resumes == 1)
    }

    /// In a flipped container, as in the popover, with its window on screen, where the banner's exit plays.
    private func makeShownSUT() -> (PausedBannerBar, NSWindow) {
        let sut = PausedBannerBar()
        let container = FlippedView(frame: CGRect(x: 0, y: 0, width: 360, height: 100))
        sut.frame = CGRect(x: 10, y: 4, width: 340, height: 44)
        container.addSubview(sut)
        let window = NSWindow(contentRect: container.frame, styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = container
        window.orderFront(nil)
        return (sut, window)
    }

    private let banner = PausedBannerViewModel(text: "Paused since 4:32", resumeTitle: "Resume")
}

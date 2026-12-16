@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct PausedBannerBarTests {
    @Test("The banner is hidden until there is one, and again once there is none and it has left") func hidden() async {
        let sut = PausedBannerBar()
        #expect(sut.isHidden)

        sut.display(banner)
        #expect(!sut.isHidden)
        #expect(sut.text.stringValue == "Paused since 4:32")
        #expect(sut.resume.title == "Resume")

        sut.display(nil)
        #expect(await eventually { sut.isHidden })
    }

    @Test("Shown, the banner settles down from 6 pt above") func reveals() throws {
        let sut = PausedBannerBar()
        sut.motion = MotionPlayer(reduceMotion: { false })

        sut.display(banner)

        let move = try #require(sut.layer?.animation(forKey: MotionPlayer.offsetKey) as? CASpringAnimation)
        #expect(move.fromValue as? NSValue == NSValue(size: CGSize(width: 0, height: 6)))
        #expect((move.perceptualDuration * 1_000).rounded() == 300)
    }

    @Test("Gone, the banner fades out moving 6 pt up, its text kept, before it's hidden") func leaves() throws {
        let sut = PausedBannerBar()
        sut.motion = MotionPlayer(reduceMotion: { false })
        sut.display(banner)

        sut.display(nil)

        #expect(!sut.isHidden)
        #expect(sut.text.stringValue == "Paused since 4:32")
        let move = try #require(sut.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        #expect(move.toValue as? NSValue == NSValue(size: CGSize(width: 0, height: 6)))
        #expect((sut.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)?.toValue as? Double == 0)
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

    private let banner = PausedBannerViewModel(text: "Paused since 4:32", resumeTitle: "Resume")
}

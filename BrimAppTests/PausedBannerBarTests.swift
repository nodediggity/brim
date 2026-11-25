@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct PausedBannerBarTests {
    @Test("The banner is hidden until there is one, and again once there is none") func hidden() {
        let sut = PausedBannerBar()
        #expect(sut.isHidden)

        sut.display(PausedBannerViewModel(text: "Paused since 4:32", resumeTitle: "Resume"))
        #expect(!sut.isHidden)
        #expect(sut.text.stringValue == "Paused since 4:32")
        #expect(sut.resume.title == "Resume")

        sut.display(nil)
        #expect(sut.isHidden)
    }

    @Test("Resume asks to resume") func resume() {
        let sut = PausedBannerBar()
        var resumes = 0
        sut.onResume = { resumes += 1 }
        sut.display(PausedBannerViewModel(text: "Paused since 4:32", resumeTitle: "Resume"))

        sut.resume.performClick(nil)

        #expect(resumes == 1)
    }
}

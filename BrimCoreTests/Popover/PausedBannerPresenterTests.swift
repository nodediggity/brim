import BrimCore
import XCTest

final class PausedBannerPresenterTests: XCTestCase {
    func test_map_whileTrackingGivesNoBanner() {
        XCTAssertNil(map(isPaused: false, pausedAt: nil))
    }

    func test_map_whilePausedSaysWhenTheNumbersFroze() {
        let pausedAt = Date(timeIntervalSince1970: 1_800_000_000 + 11 * 3_600 + 32 * 60)

        XCTAssertEqual(map(isPaused: true, pausedAt: pausedAt), PausedBannerViewModel(text: "Tracking paused · numbers frozen at 4:32", resumeTitle: "Resume"))
    }

    func test_map_whilePausedAtAnUnknownTimeSaysOnlyThatTrackingIsPaused() {
        XCTAssertEqual(map(isPaused: true, pausedAt: nil)?.text, "Tracking paused")
    }

    // MARK: - Helpers

    /// 1,800,000,000 s is 08:00 UTC, so 11:32 later is 19:32 UTC, 4:32 in Tokyo.
    private func map(isPaused: Bool, pausedAt: Date?) -> PausedBannerViewModel? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return PausedBannerPresenter.map(isPaused: isPaused, pausedAt: pausedAt, locale: Locale(identifier: "en_GB"), calendar: calendar)
    }
}

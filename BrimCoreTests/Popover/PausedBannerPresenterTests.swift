import BrimCore
import XCTest

final class PausedBannerPresenterTests: XCTestCase {
    func test_map_whileTrackingGivesNoBanner() {
        XCTAssertNil(map(pausedAt: nil))
    }

    func test_map_whilePausedSaysWhenTheNumbersFroze() {
        let pausedAt = Date(timeIntervalSince1970: 1_800_000_000 + 11 * 3_600 + 32 * 60)

        XCTAssertEqual(map(pausedAt: pausedAt), PausedBannerViewModel(text: "Tracking paused · numbers frozen at 4:32", resumeTitle: "Resume"))
    }

    // MARK: - Helpers

    /// 1,800,000,000 s is 08:00 UTC, so 11:32 later is 19:32 UTC, 4:32 in Tokyo.
    private func map(pausedAt: Date?) -> PausedBannerViewModel? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return PausedBannerPresenter.map(pausedAt: pausedAt, locale: Locale(identifier: "en_GB"), calendar: calendar)
    }
}

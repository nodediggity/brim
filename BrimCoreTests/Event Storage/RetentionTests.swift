import BrimCore
import Foundation
import XCTest

final class RetentionTests: XCTestCase {
    func test_keepsAWeekAndRestoresADayByDefault() {
        XCTAssertEqual(Retention(), Retention(days: 7))
        XCTAssertEqual(Retention.restoredDays, 1)
    }

    func test_cutoff_isTheDaysBeforeNowKeepingAtLeastADay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let dayMs: Double = 86_400_000

        XCTAssertEqual(Retention.cutoff(days: 7, before: now), now.timeIntervalSince1970 * 1000 - 7 * dayMs)
        XCTAssertEqual(Retention.cutoff(days: 0, before: now), now.timeIntervalSince1970 * 1000 - dayMs)
    }
}

import BrimCore
import Foundation
import XCTest

final class SessionWordingTests: XCTestCase {
    func test_title_isTheNumberAndStartTimeInTheLocalesShortStyle() {
        let session = makeSession(startedAt: tenFortyMs)

        XCTAssertEqual(SessionWording.title(of: session, number: 2, name: nil, locale: british, calendar: utc), "Session 2 · 10:40")
        XCTAssertEqual(SessionWording.title(of: session, number: 2, name: nil, locale: american, calendar: utc), "Session 2 · 10:40\u{202F}AM")
    }

    func test_title_followsTheCalendarsTimeZone() {
        var tokyo = utc
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!

        XCTAssertEqual(SessionWording.title(of: makeSession(startedAt: tenFortyMs), number: 1, name: nil, locale: british, calendar: tokyo), "Session 1 · 19:40")
    }

    func test_title_withoutANumberLeavesItOut() {
        XCTAssertEqual(SessionWording.title(of: makeSession(startedAt: tenFortyMs), number: nil, name: nil, locale: british, calendar: utc), "Session · 10:40")
    }

    func test_title_isTheNameWhenTheSessionHasOne() {
        XCTAssertEqual(SessionWording.title(of: makeSession(startedAt: tenFortyMs), number: 2, name: "Checkout", locale: british, calendar: utc), "Checkout")
    }

    func test_deviceLine_isAKnownSimulatorsNameAndRuntime() {
        let session = makeSession(udid: "11111111-2222")
        let simulators = [
            makeDevice(udid: "OTHER", name: "iPad", state: "Booted"),
            makeDevice(udid: "11111111-2222", name: "iPhone 17 Pro", state: "Booted"),
        ]

        XCTAssertEqual(SessionWording.deviceLine(of: session, simulators: simulators, locale: british), "iPhone 17 Pro · iOS 27.1")
    }

    func test_deviceLine_ofAnUnknownSimulatorIsItsUDIDsFirst8Characters() {
        let session = makeSession(udid: "11111111-2222")

        XCTAssertEqual(SessionWording.deviceLine(of: session, simulators: [], locale: british), "Simulator 11111111")
    }

    func test_deviceLine_withoutASimulatorIsTheMac() {
        XCTAssertEqual(SessionWording.deviceLine(of: makeSession(udid: nil), simulators: [], locale: british), "This Mac")
    }

    func test_timeSince_inWholeSecondsMinutesOrHoursRoundedDown() {
        let cases: [(seconds: Double, text: String)] = [
            (-3, "now"), (0, "now"), (4.999, "now"), (5, "5s ago"), (59.9, "59s ago"), (60, "1m ago"),
            (3_599, "59m ago"), (3_600, "1h ago"), (26 * 3_600 + 59, "26h ago"),
        ]

        for (seconds, text) in cases {
            XCTAssertEqual(SessionWording.timeSince(nowMs - seconds * 1000, now: nowMs, locale: british), text, "\(seconds)s")
        }
    }

    func test_appName_isTheGivenNameElseThePID() {
        XCTAssertEqual(SessionWording.appName("Notes", pid: 4242, locale: british), "Notes")
        XCTAssertEqual(SessionWording.appName(nil, pid: 4242, locale: british), "pid 4242")
    }

    func test_initials_areTheFirstTwoCapitalsElseTheFirstTwoWordStartsElseTheFirstTwoCharacters() {
        XCTAssertEqual(SessionWording.initials(of: "SignalSample"), "SS")
        XCTAssertEqual(SessionWording.initials(of: "Recipe Remix"), "RR")
        XCTAssertEqual(SessionWording.initials(of: "recipe-remix"), "RR")
        XCTAssertEqual(SessionWording.initials(of: "recipe remix 2"), "RR")
        XCTAssertEqual(SessionWording.initials(of: "notes"), "NO")
        XCTAssertEqual(SessionWording.initials(of: "n"), "N")
        XCTAssertEqual(SessionWording.initials(of: "pid 100"), "P1")
    }

    func test_avatarColorIndex_hashesTheBundleIDOrElseTheAppName() {
        XCTAssertEqual(SessionWording.avatarColorIndex(bundleID: "com.example.RecipeRemix", appName: "RecipeRemix"), 4)
        XCTAssertEqual(SessionWording.avatarColorIndex(bundleID: nil, appName: "RecipeRemix"), 3)
        XCTAssertEqual(SessionWording.avatarColorIndex(bundleID: "com.apple.SignalSample", appName: "SignalSample"), 1)
    }

    func test_avatarColorIndex_hashesUnicodeScalarsWrappingAt32Bits() {
        XCTAssertEqual(SessionWording.avatarColorIndex(bundleID: nil, appName: "Café"), 1)
        XCTAssertEqual(SessionWording.avatarColorIndex(bundleID: nil, appName: String(repeating: "a", count: 40)), 4)
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    /// 10:40 UTC.
    private let tenFortyMs: Double = 1_799_971_200_000 + 10 * 3_600_000 + 40 * 60_000
    private let british = Locale(identifier: "en_GB")
    private let american = Locale(identifier: "en_US")
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func makeSession(udid: String? = nil, startedAt: Double = 0) -> Session {
        Session(key: Session.Key(udid: udid, pid: 100, session: "s1"), isImplicit: false, startedAt: startedAt, lastActivity: startedAt)
    }
}

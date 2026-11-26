import BrimCore
import XCTest

final class AppNameWordingTests: XCTestCase {
    func test_appName_isTheGivenNameElseThePID() {
        let british = Locale(identifier: "en_GB")

        XCTAssertEqual(AppNameWording.appName("Notes", pid: 4242, locale: british), "Notes")
        XCTAssertEqual(AppNameWording.appName(nil, pid: 4242, locale: british), "pid 4242")
    }

    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "Shared")
    }
}

import BrimCore
import XCTest

final class MenuBarLocalizationTests: XCTestCase {
    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "MenuBar")
    }
}

import BrimCore
import XCTest

final class LocalizationTests: XCTestCase {
    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        let bundle = try brimCoreBundle()
        let tables = ["Shared", "MenuBar", "Popover", "SessionComparison", "Compare", "Export", "Inspector", "Notifications", "Settings"]

        for table in tables {
            assertLocalizedKeysExist(in: bundle, table)
        }
    }
}

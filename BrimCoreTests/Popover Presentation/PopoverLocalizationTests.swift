import BrimCore
import XCTest

final class PopoverLocalizationTests: XCTestCase {
    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "Popover")
    }
}

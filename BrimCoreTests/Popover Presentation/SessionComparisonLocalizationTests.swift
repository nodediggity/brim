import BrimCore
import XCTest

final class SessionComparisonLocalizationTests: XCTestCase {
    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "SessionComparison")
    }
}

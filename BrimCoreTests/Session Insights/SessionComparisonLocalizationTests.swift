import XCTest
import BrimCore

final class SessionComparisonLocalizationTests: XCTestCase {
    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "SessionComparison")
    }
}

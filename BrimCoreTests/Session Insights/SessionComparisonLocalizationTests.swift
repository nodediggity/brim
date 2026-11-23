import XCTest
import BrimCore

final class SessionComparisonLocalizationTests: XCTestCase {
    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        let bundle = try XCTUnwrap(Bundle.allFrameworks.first { $0.bundleIdentifier?.hasSuffix(".BrimCore") == true })

        assertLocalizedKeysExist(in: bundle, "SessionComparison")
    }
}

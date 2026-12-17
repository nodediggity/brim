import XCTest

@testable import BrimApp

final class LocalizationTests: XCTestCase {
    func test_localizedStrings_haveKeysForAllSupportedLocalizations() {
        assertLocalizedKeysExist(in: Bundle(for: AppDelegate.self), "Localizable")
    }
}

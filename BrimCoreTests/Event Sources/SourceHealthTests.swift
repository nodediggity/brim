import XCTest
import BrimCore

final class SourceHealthTests: XCTestCase {
    func test_description_namesTheUnreadableFileAndWhy() {
        let problem = SourceHealth.Problem.unreadableFile(name: "demo-session.ndjson", reason: "The file doesn't exist.")

        XCTAssertEqual(problem.description(locale: english), "Can't read demo-session.ndjson: The file doesn't exist.")
    }

    func test_description_countsTheLinesThatDidNotDecodeAndWhereTheyStart() {
        XCTAssertEqual(SourceHealth.Problem.undecodableLines(count: 3, firstLine: 2).description(locale: english), "Skipped 3 lines that didn't decode, starting at line 2.")
        XCTAssertEqual(SourceHealth.Problem.undecodableLines(count: 1, firstLine: 7).description(locale: english), "Skipped 1 line that didn't decode, starting at line 7.")
    }

    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        let bundle = try XCTUnwrap(Bundle.allFrameworks.first { $0.bundleIdentifier?.hasSuffix(".BrimCore") == true })

        assertLocalizedKeysExist(in: bundle, "SourceHealth")
    }

    // MARK: - Helpers

    private let english = Locale(identifier: "en_US")
}

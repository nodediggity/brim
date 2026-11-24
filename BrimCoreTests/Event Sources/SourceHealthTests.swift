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

    func test_description_saysTheSimulatorsCouldNotBeListedAndWhy() {
        XCTAssertEqual(
            SourceHealth.Problem.simulatorsNotListed(reason: "simctl timed out").description(locale: english),
            "Can't list simulators: simctl timed out")
    }

    func test_description_countsTheUnrecognisedLogLinesAndShowsTheLast() {
        XCTAssertEqual(
            SourceHealth.Problem.unrecognisedLogLines(count: 1, last: "odd").description(locale: english),
            "1 unrecognised Foundation Models log line; last: odd")
        XCTAssertEqual(
            SourceHealth.Problem.unrecognisedLogLines(count: 3, last: "odd").description(locale: english),
            "3 unrecognised Foundation Models log lines; last: odd")
    }

    func test_description_saysTheLogFormatIsNotUnderstood() {
        XCTAssertEqual(
            SourceHealth.Problem.logFormatNotUnderstood.description(locale: english),
            "Foundation Models log lines are arriving, but none could be read. The log's format may have changed.")
    }

    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "SourceHealth")
    }

    // MARK: - Helpers

    private let english = Locale(identifier: "en_US")
}

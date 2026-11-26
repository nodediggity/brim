import XCTest
import BrimCore

final class SourceProblemWordingTests: XCTestCase {
    func test_description_namesTheUnreadableFileAndWhy() {
        let problem = SourceHealth.Problem.unreadableFile(name: "events.ndjson", reason: "The file doesn't exist.")

        XCTAssertEqual(SourceProblemWording.description(of: problem, locale: english), "Can't read events.ndjson: The file doesn't exist.")
    }

    func test_description_countsTheLinesThatDidNotDecodeAndWhereTheyStart() {
        XCTAssertEqual(SourceProblemWording.description(of: SourceHealth.Problem.undecodableLines(count: 3, firstLine: 2), locale: english), "Skipped 3 lines that didn't decode, starting at line 2.")
        XCTAssertEqual(SourceProblemWording.description(of: SourceHealth.Problem.undecodableLines(count: 1, firstLine: 7), locale: english), "Skipped 1 line that didn't decode, starting at line 7.")
    }

    func test_description_saysTheSimulatorsCouldNotBeListedAndWhy() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.simulatorsNotListed(reason: "simctl timed out"), locale: english),
            "Can't list simulators: simctl timed out")
    }

    func test_description_countsTheUnrecognisedLogLinesAndShowsTheLast() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.unrecognisedLogLines(count: 1, last: "odd"), locale: english),
            "1 unrecognised Foundation Models log line; last: odd")
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.unrecognisedLogLines(count: 3, last: "odd"), locale: english),
            "3 unrecognised Foundation Models log lines; last: odd")
    }

    func test_description_saysTheLogFormatIsNotUnderstood() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.logFormatNotUnderstood, locale: english),
            "Foundation Models log lines are arriving, but none could be read. The log's format may have changed.")
    }

    // MARK: - Helpers

    private let english = Locale(identifier: "en_US")
}

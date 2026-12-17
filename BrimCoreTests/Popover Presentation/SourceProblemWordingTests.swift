import BrimCore
import XCTest

final class SourceProblemWordingTests: XCTestCase {
    func test_description_namesTheUnreadableFileAndWhy() {
        let problem = SourceHealth.Problem.unreadableFile(name: "events.ndjson", reason: "The file doesn't exist.")

        XCTAssertEqual(
            SourceProblemWording.description(of: problem, locale: english, home: home), "Can't read events.ndjson: The file doesn't exist.")
    }

    func test_description_countsTheLinesThatDidNotDecodeAndWhereTheyStart() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.undecodableLines(count: 3, firstLine: 2), locale: english, home: home),
            "Skipped 3 lines that didn't decode, starting at line 2.")
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.undecodableLines(count: 1, firstLine: 7), locale: english, home: home),
            "Skipped 1 line that didn't decode, starting at line 7.")
    }

    func test_description_saysTheSimulatorsCouldNotBeListedAndWhy() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.simulatorsNotListed(reason: "simctl timed out"), locale: english, home: home),
            "Can't list simulators: simctl timed out")
    }

    func test_description_countsTheUnrecognisedLogLinesAndShowsTheLast() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.unrecognisedLogLines(count: 1, last: "odd"), locale: english, home: home),
            "1 unrecognised Foundation Models log line; last: odd")
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.unrecognisedLogLines(count: 3, last: "odd"), locale: english, home: home),
            "3 unrecognised Foundation Models log lines; last: odd")
    }

    func test_description_saysTheLogFormatIsNotUnderstood() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.logFormatNotUnderstood, locale: english, home: home),
            "Foundation Models log lines are arriving, but none could be read. The log's format may have changed.")
    }

    func test_description_saysTheSocketPathIsTooLong() {
        XCTAssertEqual(
            SourceProblemWording.description(
                of: SourceHealth.Problem.socketPathTooLong(path: "/Users/someone/a/probe.sock", limit: 103), locale: english, home: home),
            "The socket path is longer than 103 bytes: ~/a/probe.sock")
    }

    func test_description_namesTheDirectoryNotCreatedAndWhy() {
        XCTAssertEqual(
            SourceProblemWording.description(
                of: SourceHealth.Problem.socketDirectoryNotCreated(directory: "/Users/someone/a/Brim", reason: "A file is in the way."),
                locale: english, home: home),
            "Couldn't create ~/a/Brim: A file is in the way.")
    }

    func test_description_saysAnotherBrimIsListening() {
        XCTAssertEqual(
            SourceProblemWording.description(
                of: SourceHealth.Problem.anotherBrimListening(path: "/Users/someone/a/probe.sock"), locale: english, home: home),
            "Another Brim is already listening on ~/a/probe.sock.")
    }

    func test_description_saysSomethingElseIsAtTheSocketPath() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.socketPathTaken(path: "/a/probe.sock"), locale: english, home: home),
            "Something other than a socket is at /a/probe.sock.")
    }

    func test_description_saysTheSocketCouldNotBeSetUpAndWhy() {
        XCTAssertEqual(
            SourceProblemWording.description(
                of: SourceHealth.Problem.socketNotSetUp(reason: "bind: Permission denied (errno 13)"), locale: english, home: home),
            "Couldn't set up the socket: bind: Permission denied (errno 13)")
    }

    func test_description_countsTheUnreadableProbeLines() {
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.unreadableProbeLines(count: 1), locale: english, home: home),
            "1 unreadable probe line")
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.unreadableProbeLines(count: 3), locale: english, home: home),
            "3 unreadable probe lines")
    }

    func test_description_namesTheAppWhoseProbeIsDegradedAndWhy() {
        XCTAssertEqual(
            SourceProblemWording.description(
                of: SourceHealth.Problem.probeDegraded(app: "Notes", detail: "no symbol table"), locale: english, home: home),
            "Probe in Notes: no symbol table")
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.probeDegraded(app: "Notes", detail: nil), locale: english, home: home),
            "Probe in Notes is degraded.")
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.probeDegraded(app: nil, detail: nil), locale: english, home: home),
            "Probe in an app is degraded.")
    }

    func test_description_namesTheAppWhoseProbeIsOffAndWhy() {
        XCTAssertEqual(
            SourceProblemWording.description(
                of: SourceHealth.Problem.probeOff(app: "Notes", detail: "BRIM_PROBE_DISABLED=1"), locale: english, home: home),
            "Probe off in Notes: BRIM_PROBE_DISABLED=1")
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.probeOff(app: "Notes", detail: nil), locale: english, home: home),
            "Probe off in Notes.")
        XCTAssertEqual(
            SourceProblemWording.description(of: SourceHealth.Problem.probeOff(app: nil, detail: "untested runtime"), locale: english, home: home),
            "Probe off in an app: untested runtime")
    }

    // MARK: - Helpers

    private let english = Locale(identifier: "en_US")
    private let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
}

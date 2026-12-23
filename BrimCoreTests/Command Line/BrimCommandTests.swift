import BrimCore
import XCTest

final class BrimCommandTests: XCTestCase {
    func test_run_takesAnAppAndDefaults() throws {
        let options = try runOptions("run", "com.example.Chat")

        XCTAssertEqual(options, BrimCommand.RunOptions(app: "com.example.Chat"))
        XCTAssertEqual(options.timeout, 120)
        XCTAssertFalse(options.includeText)
    }

    func test_run_readsEveryOption_onEitherSideOfTheApp() throws {
        var expected = BrimCommand.RunOptions(app: "com.example.Chat")
        expected.requests = 3
        expected.maxContext = .percent(75)
        expected.device = "iPhone 17"
        expected.timeout = 30
        expected.json = true
        expected.includeText = true

        XCTAssertEqual(
            try runOptions(
                "run", "--requests", "3", "--max-context", "75%", "com.example.Chat", "--device", "iPhone 17", "--timeout", "30", "--json",
                "--include-text"), expected)
        XCTAssertEqual(
            try runOptions(
                "run", "com.example.Chat", "--requests=3", "--max-context=75%", "--device=iPhone 17", "--timeout=30", "--json", "--include-text"),
            expected)
    }

    func test_run_takesAMacAppByItsBundleIdentifier() throws {
        var expected = BrimCommand.RunOptions(app: "com.example.Notes")
        expected.mac = true

        XCTAssertEqual(try runOptions("run", "com.example.Notes", "--mac"), expected)
        XCTAssertEqual(try runOptions("run", "--mac", "com.example.Notes"), expected)
    }

    func test_run_refusesAMacAppOnASimulator() {
        assertUsageError(.notTogether("--device", "--mac"), "run", "com.example.Notes", "--mac", "--device", "iPhone 17")
        assertUsageError(.notTogether("--device", "--mac"), "run", "com.example.Notes", "--device", "iPhone 17", "--mac")
        assertUsageError(.unknownOption("--mac=yes"), "run", "com.example.Notes", "--mac=yes")
    }

    func test_run_passesWhatFollowsTwoDashesToTheApp() throws {
        let options = try runOptions("run", "com.example.Chat", "--json", "--", "-scenario", "demo", "--help", "--", "--requests")

        XCTAssertEqual(options.appArguments, ["-scenario", "demo", "--help", "--", "--requests"])
        XCTAssertTrue(options.json)
        XCTAssertNil(options.requests)
    }

    func test_run_refusesWhatItCannotRead() {
        assertUsageError(.missingApp, "run")
        assertUsageError(.missingApp, "run", "--json", "--", "com.example.Chat")
        assertUsageError(.unexpectedArgument("extra"), "run", "com.example.Chat", "extra")
        assertUsageError(.unknownOption("--max-tokens"), "run", "com.example.Chat", "--max-tokens", "3")
        assertUsageError(.unknownOption("--json=yes"), "run", "com.example.Chat", "--json=yes")
        assertUsageError(.missingValue(option: "--requests"), "run", "com.example.Chat", "--requests")
        assertUsageError(.missingValue(option: "--requests"), "run", "com.example.Chat", "--requests", "--", "3")
        for value in ["0", "-1", "two"] {
            assertUsageError(.invalidValue(option: "--requests", value: value), "run", "com.example.Chat", "--requests", value)
            assertUsageError(.invalidValue(option: "--timeout", value: value), "run", "com.example.Chat", "--timeout", value)
        }
        assertUsageError(.invalidValue(option: "--max-context", value: "lots"), "run", "com.example.Chat", "--max-context", "lots")
    }

    func test_watch_takesAnAppAndALimitOrJSON() throws {
        var expected = BrimCommand.WatchOptions()
        XCTAssertEqual(try BrimCommand(arguments: ["watch"]), .watch(expected))

        expected.app = "com.example.Chat"
        expected.json = true

        XCTAssertEqual(try BrimCommand(arguments: ["watch", "--app", "com.example.Chat", "--json"]), .watch(expected))

        expected.json = false
        expected.maxContext = .percent(75)

        XCTAssertEqual(try BrimCommand(arguments: ["watch", "--app", "com.example.Chat", "--max-context", "75%"]), .watch(expected))
        assertUsageError(.notTogether("--max-context", "--json"), "watch", "--json", "--max-context", "75%")
        assertUsageError(.unexpectedArgument("com.example.Chat"), "watch", "com.example.Chat")
        assertUsageError(.unknownOption("--requests"), "watch", "--requests", "3")
    }

    func test_compare_takesTwoRuns() throws {
        var expected = BrimCommand.CompareOptions(before: "a.json", after: "b.json")
        XCTAssertEqual(try BrimCommand(arguments: ["compare", "a.json", "b.json"]), .compare(expected))

        expected.json = true

        XCTAssertEqual(try BrimCommand(arguments: ["compare", "--json", "a.json", "b.json"]), .compare(expected))
        assertUsageError(.missingRuns, "compare", "a.json")
        assertUsageError(.unexpectedArgument("c.json"), "compare", "a.json", "b.json", "c.json")
    }

    func test_helpAndVersion() throws {
        for arguments in [[], ["help"], ["--help"], ["-h"], ["--json", "--help"]] {
            XCTAssertEqual(try BrimCommand(arguments: arguments), .help(nil), "\(arguments)")
        }
        for topic in BrimCommand.Topic.allCases {
            for arguments in [[topic.rawValue, "--help"], [topic.rawValue, "--json", "-h"], ["help", topic.rawValue]] {
                XCTAssertEqual(try BrimCommand(arguments: arguments), .help(topic), "\(arguments)")
            }
        }
        assertUsageError(.unknownCommand("sessions"), "help", "sessions")
        assertUsageError(.unknownCommand("sessions"), "sessions", "--help")
        assertUsageError(.unexpectedArgument("watch"), "help", "run", "watch")
        XCTAssertEqual(try BrimCommand(arguments: ["--version"]), .version)
        XCTAssertEqual(try BrimCommand(arguments: ["version"]), .version)
    }

    func test_anythingElseIsUnknown() {
        assertUsageError(.unknownCommand("sessions"), "sessions")
        assertUsageError(.unknownOption("--json"), "--json")
    }

    // MARK: - Helpers

    private func runOptions(_ arguments: String..., file: StaticString = #filePath, line: UInt = #line) throws -> BrimCommand.RunOptions {
        guard case .run(let options) = try BrimCommand(arguments: arguments) else {
            XCTFail("Expected a run", file: file, line: line)
            return BrimCommand.RunOptions(app: "")
        }
        return options
    }

    private func assertUsageError(
        _ expected: BrimCommand.UsageError, _ arguments: String..., file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertThrowsError(try BrimCommand(arguments: arguments), "\(arguments)", file: file, line: line) { error in
            XCTAssertEqual(error as? BrimCommand.UsageError, expected, file: file, line: line)
        }
    }
}

import BrimCore
import XCTest

final class LogStreamCommandTests: XCTestCase {
    func test_arguments_streamTheSimulatorsLogThroughAShellThatEndsItWhenStandardInputCloses() {
        XCTAssertEqual(
            LogStreamCommand.arguments(udid: "A1B2", predicate: "subsystem == \"x\""),
            [
                "spawn", "A1B2", "/bin/sh", "-c",
                #"exec 3<&0; DYLD_ROOT_PATH="$SIMULATOR_ROOT" log stream --style ndjson --level info --signpost --predicate "$1" & L=$!; (read _ <&3; kill $L) >/dev/null 2>&1 & W=$!; wait $L; S=$?; kill $W 2>/dev/null; exit $S"#,
                "sh", "subsystem == \"x\"",
            ])
    }

    func test_macArguments_streamTheMacsLogThroughThePredicate() {
        XCTAssertEqual(LogStreamCommand.mac, "/usr/bin/log")
        XCTAssertEqual(
            LogStreamCommand.macArguments(predicate: "p"), ["stream", "--style", "ndjson", "--level", "info", "--signpost", "--predicate", "p"])
    }

    func test_defaultPredicate_selectsTheFoundationModelsLinesAndTheContextSize() {
        XCTAssertEqual(
            LogStreamCommand.defaultPredicate,
            #"(subsystem == "com.apple.FoundationModels" AND category IN {"Instrument", "session"}) OR (subsystem == "com.apple.tokengenerationcore" AND category == "TokenGenerator" AND eventMessage BEGINSWITH "Fetched context size")"#
        )
    }

    func test_predicate_isTheTrimmedOverride() {
        XCTAssertEqual(LogStreamCommand.predicate(override: "  category == \"x\"\n"), "category == \"x\"")
    }

    func test_predicate_isTheDefaultWithoutAnOverride() {
        for override in [nil, "", "  \n\t", LogStreamCommand.defaultPredicate, " \(LogStreamCommand.defaultPredicate)\n"] {
            XCTAssertEqual(LogStreamCommand.predicate(override: override), LogStreamCommand.defaultPredicate, "\(String(describing: override))")
        }
    }

    func test_override_isNoneWhenEmptyOrTheDefault() {
        XCTAssertNil(LogStreamCommand.override(for: ""))
        XCTAssertNil(LogStreamCommand.override(for: " \n"))
        XCTAssertNil(LogStreamCommand.override(for: " \(LogStreamCommand.defaultPredicate) "))
        XCTAssertEqual(LogStreamCommand.override(for: " category == \"x\" "), "category == \"x\"")
    }

    func test_checkArguments_showTheLastSecondOfTheSimulatorsLogThroughThePredicate() {
        XCTAssertEqual(
            LogStreamCommand.checkArguments(udid: "UDID", predicate: "category == \"x\""),
            ["spawn", "UDID", "log", "show", "--last", "1s", "--style", "ndjson", "--predicate", "category == \"x\""])
    }
}

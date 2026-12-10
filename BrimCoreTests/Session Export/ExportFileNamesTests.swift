import XCTest
import BrimCore

final class ExportFileNamesTests: XCTestCase {
    func test_suggestedName_joinsTheAppAndTheTitleAsAnEventsFile() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: "RecipeRemix", title: "Trip planner chat"), "RecipeRemix - Trip planner chat.ndjson")
    }

    func test_suggestedName_isTheTitleAloneWithoutAnApp() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: nil, title: "Trip planner chat"), "Trip planner chat.ndjson")
    }

    func test_suggestedName_replacesEachCharacterUnsafeInAFileName() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: "RecipeRemix", title: "Session 2 · 10:40"), "RecipeRemix - Session 2 · 10-40.ndjson")
        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: #"a/b\c?"d""#), "App - a-b-c--d-.ndjson")
        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: "%*|<>"), "App - -----.ndjson")
    }

    func test_suggestedName_replacesNewlinesAndControlCharacters() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: "a\nb\rc\td\u{7}e"), "App - a-b-c-d-e.ndjson")
    }

    func test_suggestedName_cutsTheNameToAHundredAndTwentyCharactersBeforeTheExtension() {
        let title = String(repeating: "x", count: 200)

        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: title), "App - " + String(repeating: "x", count: 114) + ".ndjson")
    }

    func test_suggestedName_trimsSpacesAroundTheCutName() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: " App", title: "Run "), "App - Run.ndjson")
        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: String(repeating: "x", count: 113) + " y"), "App - " + String(repeating: "x", count: 113) + ".ndjson")
    }

    func test_summaryURL_replacesTheLastExtensionBesideTheEventsFile() {
        XCTAssertEqual(ExportFileNames.summaryURL(besides: URL(fileURLWithPath: "/tmp/Run.ndjson")), URL(fileURLWithPath: "/tmp/Run.summary.json"))
        XCTAssertEqual(ExportFileNames.summaryURL(besides: URL(fileURLWithPath: "/tmp/a.b.ndjson")), URL(fileURLWithPath: "/tmp/a.b.summary.json"))
    }

    func test_summaryURL_appendsToANameWithoutAnExtension() {
        XCTAssertEqual(ExportFileNames.summaryURL(besides: URL(fileURLWithPath: "/tmp/Run")), URL(fileURLWithPath: "/tmp/Run.summary.json"))
    }
}

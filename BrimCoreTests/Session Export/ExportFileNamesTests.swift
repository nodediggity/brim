import BrimCore
import XCTest

final class ExportFileNamesTests: XCTestCase {
    func test_suggestedName_joinsTheAppAndTheTitle() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: "RecipeRemix", title: "Trip planner chat"), "RecipeRemix - Trip planner chat")
    }

    func test_suggestedName_isTheTitleAloneWithoutAnApp() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: nil, title: "Trip planner chat"), "Trip planner chat")
    }

    func test_suggestedName_replacesEachCharacterUnsafeInAFileName() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: "RecipeRemix", title: "Session 2 · 10:40"), "RecipeRemix - Session 2 · 10-40")
        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: #"a/b\c?"d""#), "App - a-b-c--d-")
        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: "%*|<>"), "App - -----")
    }

    func test_suggestedName_replacesNewlinesAndControlCharacters() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: "a\nb\rc\td\u{7}e"), "App - a-b-c-d-e")
    }

    func test_suggestedName_cutsTheNameToAHundredAndTwentyCharacters() {
        let title = String(repeating: "x", count: 200)

        XCTAssertEqual(ExportFileNames.suggestedName(app: "App", title: title), "App - " + String(repeating: "x", count: 114))
    }

    func test_suggestedName_cutsTheNameSoItsSummaryFitsTheBytesOfAFileName() {
        let name = ExportFileNames.suggestedName(app: "App", title: String(repeating: "🧪", count: 120))

        XCTAssertEqual(name, "App - " + String(repeating: "🧪", count: 59))
        XCTAssertLessThanOrEqual(ExportFileNames.summaryURL(in: URL(fileURLWithPath: "/tmp/\(name)")).lastPathComponent.utf8.count, 255)
    }

    func test_suggestedName_replacesALeadingDotSoTheFolderIsntHidden() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: nil, title: ".hidden"), "-hidden")
        XCTAssertEqual(ExportFileNames.suggestedName(app: nil, title: " .hidden"), "-hidden")
    }

    func test_suggestedName_trimsSpacesAroundTheCutName() {
        XCTAssertEqual(ExportFileNames.suggestedName(app: " App", title: "Run "), "App - Run")
        XCTAssertEqual(
            ExportFileNames.suggestedName(app: "App", title: String(repeating: "x", count: 113) + " y"), "App - " + String(repeating: "x", count: 113)
        )
    }

    func test_eventsURL_namesTheEventsFileInsideTheFolderAfterIt() {
        XCTAssertEqual(ExportFileNames.eventsURL(in: URL(fileURLWithPath: "/tmp/Run 2")), URL(fileURLWithPath: "/tmp/Run 2/Run 2.ndjson"))
    }

    func test_summaryURL_namesTheSummaryInsideTheFolderAfterIt() {
        XCTAssertEqual(ExportFileNames.summaryURL(in: URL(fileURLWithPath: "/tmp/Run 2")), URL(fileURLWithPath: "/tmp/Run 2/Run 2.summary.json"))
    }
}

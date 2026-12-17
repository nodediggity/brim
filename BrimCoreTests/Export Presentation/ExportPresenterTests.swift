import BrimCore
import Foundation
import XCTest

final class ExportPresenterTests: XCTestCase {
    func test_panel_isTitledAndSaysWhatItSavesWithTheSuggestedName() {
        XCTAssertEqual(
            ExportPresenter.panel(app: "RecipeRemix", title: "Session 2 · 10:40", hasText: false, locale: english),
            ExportPanelViewModel(
                title: "Export Session",
                message: "Saves a folder with the session's events (.ndjson) and a readable summary (.summary.json).",
                suggestedName: "RecipeRemix - Session 2 · 10-40", includeTextTitle: nil))
    }

    func test_panel_offersToIncludeTheCapturedTextOnlyWhenTheSessionHasSome() {
        XCTAssertEqual(ExportPresenter.panel(app: nil, title: "Run", hasText: true, locale: english).includeTextTitle, "Include captured text")
        XCTAssertNil(ExportPresenter.panel(app: nil, title: "Run", hasText: false, locale: english).includeTextTitle)
    }

    func test_panel_suggestsTheTitleAloneWithoutAnAppName() {
        XCTAssertEqual(
            ExportPresenter.panel(app: nil, title: "Trip planner chat", hasText: false, locale: english).suggestedName, "Trip planner chat")
    }

    func test_failure_saysNothingIsStoredForTheSession() {
        XCTAssertEqual(
            ExportPresenter.failure(SessionExportError.nothingStored, locale: english),
            ExportAlertViewModel(
                title: "Couldn't export the session",
                message: "Brim has no stored events for this session. History is kept for the retention period only."))
    }

    func test_failure_givesAnotherErrorsDescription() {
        let error = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "The disk is full."])

        XCTAssertEqual(ExportPresenter.failure(error, locale: english).message, "The disk is full.")
    }

    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "Export")
    }

    // MARK: - Helpers

    private let english = Locale(identifier: "en_GB")
}

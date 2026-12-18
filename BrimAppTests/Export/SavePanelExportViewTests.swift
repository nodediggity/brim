import AppKit
import BrimCore
import XCTest

@testable import BrimApp

@MainActor
final class SavePanelExportViewTests: XCTestCase {
    func test_alert_givesTheFailuresTitleAndText() {
        let alert = SavePanelExportView.alert(ExportAlertViewModel(title: "Couldn't export the session", message: "The disk is full."))

        XCTAssertEqual(alert.messageText, "Couldn't export the session")
        XCTAssertEqual(alert.informativeText, "The disk is full.")
    }

    func test_savePanel_offersToIncludeCapturedTextUntickedOnlyWhenTheSessionHasSome() throws {
        let with = SavePanelExportView.savePanel(panel(includeTextTitle: "Include captured text"))
        let without = SavePanelExportView.savePanel(panel(includeTextTitle: nil))

        let accessory = try XCTUnwrap(with.accessoryView)
        let checkbox = try XCTUnwrap(button(titled: "Include captured text", in: accessory))
        XCTAssertEqual(checkbox.state, .off)
        XCTAssertNil(without.accessoryView)
        XCTAssertEqual(with.title, "Export Session")
        XCTAssertEqual(with.nameFieldStringValue, "Notes - Run")
    }

    func test_destination_keepsTheTextOnlyWhenTheCheckboxIsTicked() throws {
        let folder = URL(filePath: "/tmp/Run")
        let with = SavePanelExportView.savePanel(panel(includeTextTitle: "Include captured text"))
        let without = SavePanelExportView.savePanel(panel(includeTextTitle: nil))

        XCTAssertEqual(SavePanelExportView.destination(folder, in: with), ExportDestination(folder: folder, includeText: false))
        let accessory = try XCTUnwrap(with.accessoryView)
        try XCTUnwrap(button(titled: "Include captured text", in: accessory)).performClick(nil)
        XCTAssertEqual(SavePanelExportView.destination(folder, in: with), ExportDestination(folder: folder, includeText: true))
        XCTAssertEqual(SavePanelExportView.destination(folder, in: without), ExportDestination(folder: folder, includeText: false))
    }

    func test_reveal_letsFinderComeInFrontOfBrimsWindowsThenSelectsTheFiles() {
        var calls: [String] = []
        let sut = SavePanelExportView(
            window: nil, yieldActivation: { calls.append("yield to \($0)") }, selectInFinder: { calls.append("select \($0)") })
        trackForMemoryLeaks(sut)
        let files = [URL(filePath: "/tmp/a/a.ndjson"), URL(filePath: "/tmp/a/a.summary.json")]

        sut.reveal(files)

        XCTAssertEqual(calls, ["yield to com.apple.finder", "select \(files)"])
    }

    // MARK: - Helpers

    private func panel(includeTextTitle: String?) -> ExportPanelViewModel {
        ExportPanelViewModel(title: "Export Session", message: "Saves…", suggestedName: "Notes - Run", includeTextTitle: includeTextTitle)
    }
}

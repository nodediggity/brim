import AppKit
import BrimCore
import Testing

@testable import BrimApp

@MainActor
struct SavePanelExportViewTests {
    @Test("The alert gives the failure's title and text")
    func alert() {
        let alert = SavePanelExportView.alert(ExportAlertViewModel(title: "Couldn't export the session", message: "The disk is full."))

        #expect(alert.messageText == "Couldn't export the session")
        #expect(alert.informativeText == "The disk is full.")
    }

    @Test("The panel offers to include captured text, unticked, only when the session has some")
    func includeText() throws {
        let with = SavePanelExportView.savePanel(panel(includeTextTitle: "Include captured text"))
        let without = SavePanelExportView.savePanel(panel(includeTextTitle: nil))

        let accessory = try #require(with.accessoryView)
        let checkbox = try #require(button(titled: "Include captured text", in: accessory))
        #expect(checkbox.state == .off)
        #expect(without.accessoryView == nil)
        #expect(with.title == "Export Session")
        #expect(with.nameFieldStringValue == "Notes - Run")
    }

    @Test("The destination keeps the text only when the checkbox is ticked")
    func destination() throws {
        let folder = URL(filePath: "/tmp/Run")
        let with = SavePanelExportView.savePanel(panel(includeTextTitle: "Include captured text"))
        let without = SavePanelExportView.savePanel(panel(includeTextTitle: nil))

        #expect(SavePanelExportView.destination(folder, in: with) == ExportDestination(folder: folder, includeText: false))
        let accessory = try #require(with.accessoryView)
        try #require(button(titled: "Include captured text", in: accessory)).performClick(nil)
        #expect(SavePanelExportView.destination(folder, in: with) == ExportDestination(folder: folder, includeText: true))
        #expect(SavePanelExportView.destination(folder, in: without) == ExportDestination(folder: folder, includeText: false))
    }

    @Test("Showing the files lets Finder come in front of Brim's windows, then selects them")
    func reveal() {
        var calls: [String] = []
        let view = SavePanelExportView(
            window: nil, yieldActivation: { calls.append("yield to \($0)") }, selectInFinder: { calls.append("select \($0)") })
        let files = [URL(filePath: "/tmp/a/a.ndjson"), URL(filePath: "/tmp/a/a.summary.json")]

        view.reveal(files)

        #expect(calls == ["yield to com.apple.finder", "select \(files)"])
    }

    private func panel(includeTextTitle: String?) -> ExportPanelViewModel {
        ExportPanelViewModel(title: "Export Session", message: "Saves…", suggestedName: "Notes - Run", includeTextTitle: includeTextTitle)
    }
}

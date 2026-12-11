@testable import BrimApp
import AppKit
import BrimCore
import Testing

@MainActor
struct SavePanelExportViewTests {
    @Test("The alert gives the failure's title and text")
    func alert() {
        let alert = SavePanelExportView.alert(ExportAlertViewModel(title: "Couldn't export the session", message: "The disk is full."))

        #expect(alert.messageText == "Couldn't export the session")
        #expect(alert.informativeText == "The disk is full.")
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
}

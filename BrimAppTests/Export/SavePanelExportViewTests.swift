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
}

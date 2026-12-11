import BrimCore
import Cocoa

/// The save panel and the failure alert, as sheets on a window or on their own, and Finder to show the files.
@MainActor
final class SavePanelExportView: ExportView {
    private weak var window: NSWindow?
    private let yieldActivation: @MainActor (String) -> Void
    private let selectInFinder: @MainActor ([URL]) -> Void

    init(
        window: NSWindow?,
        yieldActivation: @escaping @MainActor (String) -> Void = { NSApp.yieldActivation(toApplicationWithBundleIdentifier: $0) },
        selectInFinder: @escaping @MainActor ([URL]) -> Void = { NSWorkspace.shared.activateFileViewerSelecting($0) }
    ) {
        self.window = window
        self.yieldActivation = yieldActivation
        self.selectInFinder = selectInFinder
    }

    func chooseDestination(_ panel: ExportPanelViewModel) async -> URL? {
        let savePanel = Self.savePanel(panel)
        let response = if let window {
            await withCheckedContinuation { continuation in savePanel.beginSheetModal(for: window) { continuation.resume(returning: $0) } }
        } else {
            activatedModal { savePanel.runModal() }
        }
        return response == .OK ? savePanel.url : nil
    }

    func showFailure(_ alert: ExportAlertViewModel) {
        let alert = Self.alert(alert)
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            _ = activatedModal { alert.runModal() }
        }
    }

    /// Finder comes forward only when Brim yields to it, or it opens behind Brim's active window.
    func reveal(_ urls: [URL]) {
        yieldActivation("com.apple.finder")
        selectInFinder(urls)
    }

    private static func savePanel(_ viewModel: ExportPanelViewModel) -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = viewModel.title
        panel.message = viewModel.message
        panel.nameFieldStringValue = viewModel.suggestedName
        panel.canCreateDirectories = true
        return panel
    }

    static func alert(_ viewModel: ExportAlertViewModel) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = viewModel.title
        alert.informativeText = viewModel.message
        return alert
    }

    /// Brim is an agent app, so it comes forward first, or the panel opens behind the app in front.
    private func activatedModal(_ run: () -> NSApplication.ModalResponse) -> NSApplication.ModalResponse {
        NSApp.activate()
        return run()
    }
}

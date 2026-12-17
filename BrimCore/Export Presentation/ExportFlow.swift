import Foundation

/// Where an export asks where to save, tells of a failure, and shows the files it wrote.
@MainActor
public protocol ExportView: AnyObject {
    /// `nil` when cancelled.
    func chooseDestination(_ panel: ExportPanelViewModel) async -> ExportDestination?
    func showFailure(_ alert: ExportAlertViewModel)
    func reveal(_ urls: [URL])
}

/// Runs an export through its view.
@MainActor
public enum ExportFlow {
    /// Prepares before asking where to save, so a session with nothing stored fails without a panel. Does nothing without a
    /// session, or when the panel is cancelled.
    public static func run(
        prepare: () async throws -> PreparedExport?, write: (PreparedExport, ExportDestination) async throws -> [URL], view: any ExportView,
        locale: Locale
    ) async {
        do {
            guard let prepared = try await prepare(), let destination = await view.chooseDestination(prepared.panel) else { return }
            view.reveal(try await write(prepared, destination))
        } catch {
            view.showFailure(ExportPresenter.failure(error, locale: locale))
        }
    }
}

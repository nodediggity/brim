/// A session's export, read from the history and waiting for where to save it.
public struct PreparedExport: Sendable, Hashable {
    public let panel: ExportPanelViewModel
    public let export: SessionExport

    public init(panel: ExportPanelViewModel, export: SessionExport) {
        self.panel = panel
        self.export = export
    }
}

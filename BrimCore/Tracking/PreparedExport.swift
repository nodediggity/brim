/// The session to export, checked to have stored events, and the panel asking where to save it.
public struct PreparedExport: Sendable, Hashable {
    public let key: Session.Key
    public let panel: ExportPanelViewModel

    public init(key: Session.Key, panel: ExportPanelViewModel) {
        self.key = key
        self.panel = panel
    }
}

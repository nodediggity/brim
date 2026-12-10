/// The save panel's wording and the file name it suggests.
public struct ExportPanelViewModel: Sendable, Hashable {
    public let title: String
    public let message: String
    public let suggestedName: String

    public init(title: String, message: String, suggestedName: String) {
        self.title = title
        self.message = message
        self.suggestedName = suggestedName
    }
}

/// The alert shown when an export fails.
public struct ExportAlertViewModel: Sendable, Hashable {
    public let title: String
    public let message: String

    public init(title: String, message: String) {
        self.title = title
        self.message = message
    }
}

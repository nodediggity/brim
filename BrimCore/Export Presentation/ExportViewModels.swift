import Foundation

/// The save panel's wording and the file name it suggests.
public struct ExportPanelViewModel: Sendable, Hashable {
    public let title: String
    public let message: String
    public let suggestedName: String
    /// The checkbox's title, only when the session has captured text.
    public let includeTextTitle: String?

    public init(title: String, message: String, suggestedName: String, includeTextTitle: String?) {
        self.title = title
        self.message = message
        self.suggestedName = suggestedName
        self.includeTextTitle = includeTextTitle
    }
}

/// Where the save panel puts an export, and whether its files keep the captured text.
public struct ExportDestination: Sendable, Hashable {
    public let folder: URL
    public let includeText: Bool

    public init(folder: URL, includeText: Bool) {
        self.folder = folder
        self.includeText = includeText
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

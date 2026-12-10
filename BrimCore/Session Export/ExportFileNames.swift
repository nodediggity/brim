import Foundation

/// The names of an export's two files: the events and the summary beside them.
public enum ExportFileNames {
    /// The longest name suggested, in characters, before its extension.
    public static let maxLength = 120

    /// `<app> - <title>.ndjson`, or `<title>.ndjson` without an app, with the characters unsafe in a file name replaced by `-`.
    public static func suggestedName(app: String?, title: String) -> String {
        let unsafe = CharacterSet(charactersIn: #"/:\?%*|"<>"#).union(.newlines).union(.controlCharacters)
        let safe = (app.map { "\($0) - \(title)" } ?? title).unicodeScalars.map { unsafe.contains($0) ? "-" : String($0) }.joined()
        return String(safe.prefix(maxLength)).trimmingCharacters(in: .whitespaces) + ".ndjson"
    }

    /// The events file's last extension, if any, replaced by `summary.json`.
    public static func summaryURL(besides events: URL) -> URL {
        events.deletingPathExtension().appendingPathExtension("summary.json")
    }
}

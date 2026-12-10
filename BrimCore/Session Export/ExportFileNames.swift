import Foundation

/// The names of an export's folder and of its two files inside, the events and the summary.
public enum ExportFileNames {
    /// The longest name suggested, in characters.
    public static let maxLength = 120

    /// `<app> - <title>`, or `<title>` without an app, with the characters unsafe in a file name replaced by `-`.
    public static func suggestedName(app: String?, title: String) -> String {
        let unsafe = CharacterSet(charactersIn: #"/:\?%*|"<>"#).union(.newlines).union(.controlCharacters)
        let safe = (app.map { "\($0) - \(title)" } ?? title).unicodeScalars.map { unsafe.contains($0) ? "-" : String($0) }.joined()
        return String(safe.prefix(maxLength)).trimmingCharacters(in: .whitespaces)
    }

    public static func eventsURL(in folder: URL) -> URL {
        file(in: folder, extension: "ndjson")
    }

    public static func summaryURL(in folder: URL) -> URL {
        file(in: folder, extension: "summary.json")
    }

    private static func file(in folder: URL, extension: String) -> URL {
        folder.appendingPathComponent(folder.lastPathComponent).appendingPathExtension(`extension`)
    }
}

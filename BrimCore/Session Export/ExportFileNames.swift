import Foundation

/// The names of an export's folder and of its two files inside, the events and the summary.
public enum ExportFileNames {
    /// The longest name suggested, in characters.
    private static let maxLength = 120
    /// Leaves room for `.summary.json` in the 255 bytes a file name may take.
    private static let maxBytes = 255 - ".summary.json".utf8.count

    /// `<app> - <title>`, or `<title>` without an app, with the characters unsafe in a file name replaced by `-`, and a
    /// leading dot too, so the folder isn't hidden.
    public static func suggestedName(app: String?, title: String) -> String {
        let unsafe = CharacterSet(charactersIn: #"/:\?%*|"<>"#).union(.newlines).union(.controlCharacters)
        let safe = (app.map { "\($0) - \(title)" } ?? title).unicodeScalars.map { unsafe.contains($0) ? "-" : String($0) }.joined()
        var name = String(safe.prefix(maxLength))
        while name.utf8.count > maxBytes { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.hasPrefix(".") ? "-" + name.dropFirst() : name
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

import Foundation

/// The `simctl` arguments that stream a simulator's unified log, and the predicate that picks its lines.
public enum LogStreamCommand {
    /// The Foundation Models lines the parser reads, and the lines that give the model's context size.
    public static let defaultPredicate = #"(subsystem == "com.apple.FoundationModels" AND category IN {"Instrument", "session"}) OR (subsystem == "com.apple.tokengenerationcore" AND category == "TokenGenerator" AND eventMessage BEGINSWITH "Fetched context size")"#

    /// `--level info` because the lines with token counts are logged at Info; `--signpost` for iOS 26's signposts.
    public static func arguments(udid: String, predicate: String) -> [String] {
        ["spawn", udid, "log", "stream", "--style", "ndjson", "--level", "info", "--signpost", "--predicate", predicate]
    }

    /// The override to keep for what the user typed: trimmed, and none when empty or the default.
    public static func override(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == defaultPredicate ? nil : trimmed
    }

    /// The predicate in effect for an override.
    public static func predicate(override: String?) -> String {
        override.flatMap(Self.override(for:)) ?? defaultPredicate
    }

    /// The arguments for `simctl` that show the last second of a simulator's log through `predicate`, which
    /// fails when the simulator's `log` rejects the predicate.
    public static func checkArguments(udid: String, predicate: String) -> [String] {
        ["spawn", udid, "log", "show", "--last", "1s", "--style", "ndjson", "--predicate", predicate]
    }
}

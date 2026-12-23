import Foundation

/// The `simctl` arguments that stream a simulator's unified log, and the predicate that picks its lines.
public enum LogStreamCommand {
    /// The Foundation Models lines the parser reads, and the lines that give the model's context size.
    public static let defaultPredicate =
        #"(subsystem == "com.apple.FoundationModels" AND category IN {"Instrument", "session"}) OR (subsystem == "com.apple.tokengenerationcore" AND category == "TokenGenerator" AND eventMessage BEGINSWITH "Fetched context size")"#

    /// `--level info` because the lines with token counts are logged at Info; `--signpost` for iOS 26's signposts.
    ///
    /// `log stream` runs under the simulator's shell, which ends it once standard input reaches end of file: a
    /// sandboxed `simctl` can't pass a signal on to the process it spawned, so closing standard input is how the
    /// stream is stopped. The predicate is the shell's first argument, never part of the script.
    public static func arguments(udid: String, predicate: String) -> [String] {
        ["spawn", udid, "/bin/sh", "-c", streamScript, "sh", predicate]
    }

    /// A simulator's shell doesn't pass `DYLD_ROOT_PATH` on, which the simulator's `log` needs. A command run in the
    /// background reads the null device, so the watcher reads the shell's standard input through descriptor 3. When
    /// `log` exits by itself, the shell ends the watcher, so it can't later signal a pid that has been reused.
    private static let streamScript =
        #"exec 3<&0; DYLD_ROOT_PATH="$SIMULATOR_ROOT" log stream --style ndjson --level info --signpost --predicate "$1" & L=$!; (read _ <&3; kill $L) >/dev/null 2>&1 & W=$!; wait $L; S=$?; kill $W 2>/dev/null; exit $S"#

    /// The Mac's own `log`, which a sandboxed app can't run.
    public static let mac = "/usr/bin/log"

    public static func macArguments(predicate: String) -> [String] {
        ["stream", "--style", "ndjson", "--level", "info", "--signpost", "--predicate", predicate]
    }

    /// The override to keep for what the user typed: trimmed, and none when empty or the default.
    public static func override(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == defaultPredicate ? nil : trimmed
    }

    public static func predicate(override: String?) -> String {
        override.flatMap(Self.override(for:)) ?? defaultPredicate
    }

    /// Shows the last second of the log, failing when the simulator's `log` rejects the predicate.
    public static func checkArguments(udid: String, predicate: String) -> [String] {
        ["spawn", udid, "log", "show", "--last", "1s", "--style", "ndjson", "--predicate", predicate]
    }
}

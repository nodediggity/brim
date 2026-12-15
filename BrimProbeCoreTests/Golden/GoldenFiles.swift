import Foundation

/// The golden files and the raw captures they were recorded from, named `<kind>-<runtime>-<run>.ndjson`.
enum GoldenFiles {
    static let directory = RepositoryFiles.url("BrimProbeCoreTests/Golden/Files")

    static func all(prefix: String) throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "ndjson" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}

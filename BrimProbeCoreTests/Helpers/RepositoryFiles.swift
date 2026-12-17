import Foundation

/// Files of the repository the tests were built from.
enum RepositoryFiles {
    static func url(_ path: String, file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // Helpers
            .deletingLastPathComponent()  // BrimProbeCoreTests
            .deletingLastPathComponent()
            .appendingPathComponent(path)
    }
}

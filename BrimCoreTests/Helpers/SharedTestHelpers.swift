import XCTest

/// An error that stands for any failure, told apart from others by equality.
struct AnyError: Error, Equatable {}

func anyError() -> AnyError {
    AnyError()
}

extension XCTestCase {
    /// A new, empty temporary directory, removed when the test ends.
    func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("brim-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }
}

/// Fails unless `operation` throws `AnyError`.
@MainActor
func assertThrowsAnyError(_ operation: () async throws -> Void, file: StaticString = #filePath, line: UInt = #line) async {
    do {
        try await operation()
        XCTFail("Expected an error", file: file, line: line)
    } catch {
        XCTAssertEqual(error as? AnyError, anyError(), file: file, line: line)
    }
}

/// Fails unless `operation` throws `expected`.
func assertThrows<T, E: Error & Equatable>(
    _ operation: @autoclosure () async throws -> T, _ expected: E, file: StaticString = #filePath, line: UInt = #line
) async {
    do {
        _ = try await operation()
        XCTFail("Expected \(expected)", file: file, line: line)
    } catch {
        XCTAssertEqual(error as? E, expected, "\(error)", file: file, line: line)
    }
}

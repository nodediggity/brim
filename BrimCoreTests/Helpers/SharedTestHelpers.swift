import XCTest

/// An error that stands for any failure, told apart from others by equality.
struct AnyError: Error, Equatable {}

func anyError() -> AnyError {
    AnyError()
}

/// Fails unless `operation` throws `AnyError`.
func assertThrowsAnyError(_ operation: () async throws -> Void, file: StaticString = #filePath, line: UInt = #line) async {
    do {
        try await operation()
        XCTFail("Expected an error", file: file, line: line)
    } catch {
        XCTAssertEqual(error as? AnyError, anyError(), file: file, line: line)
    }
}

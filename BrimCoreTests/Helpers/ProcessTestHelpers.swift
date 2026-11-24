import XCTest

extension XCTestCase {
    /// Waits up to two seconds for the file, then a little longer so its writer has finished.
    func waitForFile(_ path: String) async throws {
        for _ in 0..<200 where !FileManager.default.fileExists(atPath: path) {
            try await Task.sleep(for: .milliseconds(10))
        }
        try await Task.sleep(for: .milliseconds(50))
    }

    /// Fails unless the process whose pid the script wrote ends within two seconds.
    func assertEnds(pidIn path: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        try await waitForFile(path)
        let text = try String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let pid = try XCTUnwrap(pid_t(text), file: file, line: line)
        for _ in 0..<200 where kill(pid, 0) == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotEqual(kill(pid, 0), 0, "process \(pid) still running", file: file, line: line)
    }
}

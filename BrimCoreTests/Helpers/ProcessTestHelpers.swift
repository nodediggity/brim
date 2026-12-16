import XCTest

/// A shell script that writes its pid to `path` in one step, so a reader never sees it half written, then runs `command`.
func pidWritingScript(_ path: String, then command: String = "exec sleep 5") -> String {
    "echo $$ > '\(path).tmp' && mv '\(path).tmp' '\(path)'; \(command)"
}

/// An executable shell script named `name` in `directory` that runs `body`.
func makeExecutableScript(named name: String, body: String, in directory: URL) throws -> URL {
    let url = directory.appendingPathComponent(name)
    try Data("#!/bin/sh\n\(body)\n".utf8).write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url
}

/// Waits up to ten seconds for the file.
func waitForFile(_ path: String) async throws {
    let deadline = ContinuousClock.now + .seconds(10)
    while !FileManager.default.fileExists(atPath: path), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
}

func pid(in path: String) throws -> pid_t {
    try XCTUnwrap(pid_t(String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
}

/// Every line, until the stream finishes or throws.
func collectLines(_ stream: AsyncThrowingStream<String, any Error>) async throws -> [String] {
    var lines: [String] = []
    for try await line in stream {
        lines.append(line)
    }
    return lines
}

/// Fails unless the process whose pid the script wrote ends within ten seconds.
func assertEnds(pidIn path: String, file: StaticString = #filePath, line: UInt = #line) async throws {
    try await waitForFile(path)
    let pid = try pid(in: path)
    let deadline = ContinuousClock.now + .seconds(10)
    while kill(pid, 0) == 0, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    XCTAssertNotEqual(kill(pid, 0), 0, "process \(pid) still running", file: file, line: line)
}

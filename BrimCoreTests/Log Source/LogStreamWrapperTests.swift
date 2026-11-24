import XCTest
import BrimCore

/// Runs the shell script the stream command spawns in the simulator on the host, with a fake `log` first on the path.
final class LogStreamWrapperTests: XCTestCase {
    func test_wrapper_passesThePredicateToLogUntouched() throws {
        let predicate = ##"subsystem == "x" AND eventMessage CONTAINS "$(touch pwned); 'q' \ `touch pwned`"##
        let wrapper = try makeWrapper(fakeLog: #"printf '%s\n' "$@"; exec sleep 30"#, predicate: predicate)

        let lines = try wrapper.readLines(count: 8)
        wrapper.closeStandardInput()

        XCTAssertEqual(lines, ["stream", "--style", "ndjson", "--level", "info", "--signpost", "--predicate", predicate])
        XCTAssertFalse(FileManager.default.fileExists(atPath: wrapper.directory.appendingPathComponent("pwned").path))
    }

    func test_wrapper_endsLogWhenStandardInputCloses() throws {
        let wrapper = try makeWrapper(fakeLog: #"echo $$; exec sleep 30"#)
        let logPID = try XCTUnwrap(pid_t(try wrapper.readLines(count: 1)[0]))
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertEqual(kill(logPID, 0), 0, "Expected log running while standard input is open")

        wrapper.closeStandardInput()

        XCTAssertTrue(wrapper.waitForExit(within: .seconds(2)), "Expected the wrapper to exit")
        XCTAssertTrue(waitUntilGone(logPID), "Expected log to end")
    }

    func test_wrapper_endsWithLogsStatusWhenLogExitsByItself() throws {
        let wrapper = try makeWrapper(fakeLog: "exit 64")

        XCTAssertTrue(wrapper.waitForExit(within: .seconds(2)), "Expected the wrapper to exit while standard input is open")
        XCTAssertEqual(wrapper.process.terminationStatus, 64)
        wrapper.closeStandardInput()
    }

    // MARK: - Helpers

    private final class Wrapper {
        let process = Process()
        let directory: URL
        private let input = Pipe()
        private let output = Pipe()
        private var buffer = ""

        init(arguments: [String], directory: URL) throws {
            self.directory = directory
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = arguments
            process.currentDirectoryURL = directory
            process.environment = ["PATH": "\(directory.path):/usr/bin:/bin"]
            process.standardInput = input
            process.standardOutput = output
            try process.run()
        }

        func readLines(count: Int) throws -> [String] {
            while buffer.filter({ $0 == "\n" }).count < count {
                let data = output.fileHandleForReading.availableData
                if data.isEmpty { break }
                buffer += String(decoding: data, as: UTF8.self)
            }
            return Array(buffer.split(separator: "\n", omittingEmptySubsequences: false).prefix(count).map(String.init))
        }

        func closeStandardInput() {
            try? input.fileHandleForWriting.close()
        }

        func waitForExit(within duration: Duration) -> Bool {
            let deadline = ContinuousClock.now + duration
            while process.isRunning && ContinuousClock.now < deadline {
                Thread.sleep(forTimeInterval: 0.01)
            }
            return !process.isRunning
        }

        deinit {
            closeStandardInput()
            if process.isRunning { process.terminate() }
        }
    }

    /// The stream command's script, run with `/bin/sh` as `simctl spawn` would, and `fakeLog` as the `log` it starts.
    private func makeWrapper(fakeLog: String, predicate: String = "subsystem == \"x\"", file: StaticString = #filePath, line: UInt = #line) throws -> Wrapper {
        let directory = try makeTemporaryDirectory()
        let log = directory.appendingPathComponent("log")
        try "#!/bin/sh\n\(fakeLog)\n".write(to: log, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: log.path)
        let arguments = LogStreamCommand.arguments(udid: "UDID", predicate: predicate)
        XCTAssertEqual(Array(arguments.prefix(3)), ["spawn", "UDID", "/bin/sh"], file: file, line: line)
        let wrapper = try Wrapper(arguments: Array(arguments.dropFirst(3)), directory: directory)
        return wrapper
    }

    private func waitUntilGone(_ pid: pid_t) -> Bool {
        for _ in 0..<200 where kill(pid, 0) == 0 {
            Thread.sleep(forTimeInterval: 0.01)
        }
        return kill(pid, 0) != 0
    }
}

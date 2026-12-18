import BrimCore
import XCTest

/// Runs the shell script the stream command spawns in the simulator on the host, with a fake `log` first on the path.
final class LogStreamWrapperTests: XCTestCase {
    func test_wrapper_passesThePredicateToLogUntouched() throws {
        let predicate = ##"subsystem == "x" AND eventMessage CONTAINS "$(touch pwned); 'q' \ `touch pwned`"##
        let wrapper = try makeWrapper(fakeLog: #"printf '%s\n' "$@"; exec sleep 30"#, predicate: predicate)

        let lines = wrapper.readLines(count: 8)

        XCTAssertEqual(lines, ["stream", "--style", "ndjson", "--level", "info", "--signpost", "--predicate", predicate])
        XCTAssertFalse(FileManager.default.fileExists(atPath: wrapper.directory.appendingPathComponent("pwned").path))
    }

    func test_wrapper_endsLogWhenStandardInputCloses() async throws {
        let gate = try NamedPipe(in: makeTemporaryDirectory())
        let wrapper = try makeWrapper(fakeLog: "echo $$; : < '\(gate.path)'; echo running; exec sleep 30")
        let pid = try XCTUnwrap(wrapper.readLines(count: 1).first.flatMap { pid_t($0) })
        await gate.open()
        XCTAssertEqual(wrapper.readLines(count: 1), ["running"], "Expected log running while standard input is open")

        wrapper.closeStandardInput()

        XCTAssertTrue(wrapper.waitForExit(within: .seconds(10)), "Expected the wrapper to exit")
        await assertEnds(pid)
    }

    func test_wrapper_endsWithLogsStatusWhenLogExitsByItself() throws {
        let wrapper = try makeWrapper(fakeLog: "exit 64")

        XCTAssertTrue(wrapper.waitForExit(within: .seconds(10)), "Expected the wrapper to exit while standard input is open")
        XCTAssertEqual(wrapper.process.terminationStatus, 64)
    }

    func test_wrapper_endsTheWatcherWhenLogExitsByItself() async throws {
        let predicate = "subsystem == \"\(UUID().uuidString)\""
        let wrapper = try makeWrapper(fakeLog: "exit 64", predicate: predicate)

        XCTAssertTrue(wrapper.waitForExit(within: .seconds(10)), "Expected the wrapper to exit while standard input is open")

        for pid in try processes(matching: predicate) {
            await assertEnds(pid)
        }
    }

    // MARK: - Helpers

    private final class Wrapper {
        let process = Process()
        let directory: URL
        private let input = Pipe()
        private let output = Pipe()
        private let exited = DispatchSemaphore(value: 0)
        private var buffer = Data()

        init(arguments: [String], directory: URL) throws {
            self.directory = directory
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = arguments
            process.currentDirectoryURL = directory
            process.environment = ["PATH": "\(directory.path):/usr/bin:/bin"]
            process.standardInput = input
            process.standardOutput = output
            process.terminationHandler = { [exited] _ in exited.signal() }
            try process.run()
        }

        /// The next `count` lines, or fewer if the output ends first.
        func readLines(count: Int) -> [String] {
            var lines: [String] = []
            while lines.count < count {
                if let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                    lines.append(String(decoding: buffer[..<newline], as: UTF8.self))
                    buffer.removeSubrange(...newline)
                    continue
                }
                let data = output.fileHandleForReading.availableData
                guard !data.isEmpty else { break }
                buffer.append(data)
            }
            return lines
        }

        func closeStandardInput() {
            try? input.fileHandleForWriting.close()
        }

        func waitForExit(within duration: Duration) -> Bool {
            exited.wait(timeout: .now() + .seconds(Int(duration.components.seconds))) == .success
        }

        deinit {
            closeStandardInput()
            if process.isRunning { process.terminate() }
        }
    }

    /// The stream command's script, run with `/bin/sh` as `simctl spawn` would, and `fakeLog` as the `log` it starts.
    /// Runs in its own temporary directory, so relative paths in `fakeLog` land there.
    private func makeWrapper(fakeLog: String, predicate: String = "subsystem == \"x\"") throws -> Wrapper {
        let directory = try makeTemporaryDirectory()
        _ = try makeExecutableScript(named: "log", body: fakeLog, in: directory)
        let arguments = LogStreamCommand.arguments(udid: "UDID", predicate: predicate)
        return try Wrapper(arguments: Array(arguments.dropFirst(3)), directory: directory)
    }

    /// The pids of the processes with `text` in their arguments.
    private func processes(matching text: String) throws -> [pid_t] {
        let pgrep = Process()
        let output = Pipe()
        pgrep.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        pgrep.arguments = ["-f", text]
        pgrep.standardOutput = output
        try pgrep.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        pgrep.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { pid_t($0) }
    }
}

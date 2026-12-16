import BrimCore
import Synchronization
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
        let wrapper = try makeWrapper(fakeLog: pidWritingScript("pid", then: "exec sleep 30"))
        let pidFile = wrapper.directory.appendingPathComponent("pid").path
        try await waitForFile(pidFile)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(kill(try pid(in: pidFile), 0), 0, "Expected log running while standard input is open")

        wrapper.closeStandardInput()

        XCTAssertTrue(wrapper.waitForExit(within: .seconds(10)), "Expected the wrapper to exit")
        try await assertEnds(pidIn: pidFile)
    }

    func test_wrapper_endsWithLogsStatusWhenLogExitsByItself() throws {
        let wrapper = try makeWrapper(fakeLog: "exit 64")

        XCTAssertTrue(wrapper.waitForExit(within: .seconds(10)), "Expected the wrapper to exit while standard input is open")
        XCTAssertEqual(wrapper.process.terminationStatus, 64)
    }

    func test_wrapper_endsTheWatcherWhenLogExitsByItself() throws {
        let predicate = "subsystem == \"\(UUID().uuidString)\""
        let wrapper = try makeWrapper(fakeLog: "exit 64", predicate: predicate)

        XCTAssertTrue(wrapper.waitForExit(within: .seconds(10)), "Expected the wrapper to exit while standard input is open")

        XCTAssertTrue(waitUntilNoProcess(matching: predicate), "Expected no shell left waiting on standard input")
    }

    // MARK: - Helpers

    private final class Wrapper {
        let process = Process()
        let directory: URL
        private let input = Pipe()
        private let output = Pipe()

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

        /// The first `count` lines, or fewer if they haven't all arrived within ten seconds.
        func readLines(count: Int) -> [String] {
            let text = Mutex((received: "", ended: false))
            output.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                text.withLock {
                    $0.received += String(decoding: data, as: UTF8.self)
                    $0.ended = data.isEmpty
                }
                if data.isEmpty { handle.readabilityHandler = nil }
            }
            let deadline = ContinuousClock.now + .seconds(10)
            while ContinuousClock.now < deadline, text.withLock({ !$0.ended && $0.received.filter { $0 == "\n" }.count < count }) {
                Thread.sleep(forTimeInterval: 0.01)
            }
            output.fileHandleForReading.readabilityHandler = nil
            return Array(text.withLock { $0.received }.split(separator: "\n", omittingEmptySubsequences: false).prefix(count).map(String.init))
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
    /// Runs in its own temporary directory, so relative paths in `fakeLog` land there.
    private func makeWrapper(fakeLog: String, predicate: String = "subsystem == \"x\"") throws -> Wrapper {
        let directory = try makeTemporaryDirectory()
        _ = try makeExecutableScript(named: "log", body: fakeLog, in: directory)
        let arguments = LogStreamCommand.arguments(udid: "UDID", predicate: predicate)
        return try Wrapper(arguments: Array(arguments.dropFirst(3)), directory: directory)
    }

    /// Whether, within ten seconds, no process has `text` in its arguments.
    private func waitUntilNoProcess(matching text: String) -> Bool {
        let deadline = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < deadline {
            let pgrep = Process()
            pgrep.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
            pgrep.arguments = ["-f", text]
            pgrep.standardOutput = FileHandle.nullDevice
            guard (try? pgrep.run()) != nil else { return false }
            pgrep.waitUntilExit()
            if pgrep.terminationStatus == 1 { return true }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return false
    }
}

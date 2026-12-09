import Foundation

/// The one way Brim starts child processes: an absolute executable and an array of arguments, no shell. A command run
/// to the end reads standard input from the null device; a stream's standard input stays open until it is ended.
public final class ProcessRunner: Sendable {
    /// A child that exited with a non-zero status, or was ended by a signal.
    public struct NonZeroExit: Error, Hashable {
        public let command: [String]
        /// The exit code, or the signal's number when `endedBySignal`.
        public let status: Int32
        public let endedBySignal: Bool
        /// The last 4 KiB of what the child wrote to standard error.
        public let standardError: String

        public init(command: [String], status: Int32, endedBySignal: Bool, standardError: String) {
            self.command = command
            self.status = status
            self.endedBySignal = endedBySignal
            self.standardError = standardError
        }

        init(running command: [String], exit: RunningProcess.Exit, standardError: String) {
            self.init(command: command, status: exit.status, endedBySignal: exit.bySignal, standardError: standardError)
        }
    }

    /// A command that ran past its timeout.
    public struct TimedOut: Error, Hashable {
        public let command: [String]
        public let timeout: Duration

        public init(command: [String], timeout: Duration) {
            self.command = command
            self.timeout = timeout
        }
    }

    private static let standardErrorLimit = 4096

    private let registry = ProcessRegistry()

    private let gracePeriod: Duration

    /// `gracePeriod` is how long a child sent SIGTERM has to exit before it is sent SIGKILL.
    public init(gracePeriod: Duration = .seconds(1)) {
        self.gracePeriod = gracePeriod
    }

    public var runningCount: Int {
        registry.count
    }

    /// Closes every running child's standard input and sends it SIGTERM, waits for them to exit, for up to the grace
    /// period, then sends SIGKILL to any still running. Blocks the calling thread meanwhile, so it can be called as the
    /// app quits.
    public func terminateAll() {
        registry.terminateAll(gracePeriod: gracePeriod)
    }

    /// Runs a command to the end and gives its standard output. `environment` is merged over Brim's own, the given
    /// values winning. When `timeout` passes, or the calling task is cancelled, the child is sent SIGTERM, and SIGKILL
    /// after the grace period if still running; the call throws at once, without waiting for the child to end.
    public func output(
        _ executable: String, _ arguments: [String], environment: [String: String] = [:], timeout: Duration
    ) async throws -> Data {
        try Task.checkCancellation()
        let command = [executable] + arguments
        let running = try RunningProcess(
            executable, arguments, environment: environment, capturesStandardError: true, keepsStandardInputOpen: false,
            gracePeriod: gracePeriod, registry: registry)
        return try await withThrowingTaskGroup(of: Data.self) { group in
            group.addTask {
                try await Self.result(of: running, command: command)
            }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw TimedOut(command: command, timeout: timeout)
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }
    }

    /// Streams a command's standard output a line at a time while it runs, with standard error discarded. The stream
    /// finishes when the child exits, throwing `NonZeroExit` after the last line for a non-zero status. When the
    /// consumer stops or is cancelled, the child's standard input is closed and it is sent SIGTERM, and SIGKILL after
    /// the grace period if still running, and no error is reported. Lines not yet consumed are kept without limit.
    public func lines(_ executable: String, _ arguments: [String]) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let running: RunningProcess
            do {
                running = try RunningProcess(
                    executable, arguments, environment: [:], capturesStandardError: false, keepsStandardInputOpen: true,
                    gracePeriod: gracePeriod, registry: registry)
            } catch {
                continuation.finish(throwing: error)
                return
            }
            // Once the consumer has gone, the stream drops whatever the reader still yields, so ending the child is enough.
            continuation.onTermination = { _ in
                running.terminate()
            }
            Task {
                var splitter = LineSplitter()
                for await chunk in running.standardOutput {
                    for line in splitter.append(chunk) {
                        continuation.yield(line)
                    }
                }
                if let last = splitter.finish() {
                    continuation.yield(last)
                }
                let exit = await running.exit()
                continuation.finish(throwing: exit.status == 0 ? nil : NonZeroExit(running: [executable] + arguments, exit: exit, standardError: ""))
            }
        }
    }

    private static func result(of running: RunningProcess, command: [String]) async throws -> Data {
        try await withTaskCancellationHandler {
            var output = Data()
            for await chunk in running.standardOutput {
                output.append(chunk)
            }
            var errorTail = Data()
            if let standardError = running.standardError {
                for await chunk in standardError {
                    errorTail = Data((errorTail + chunk).suffix(standardErrorLimit))
                }
            }
            let exit = await running.exit()
            try Task.checkCancellation()
            guard exit.status == 0 else {
                throw NonZeroExit(running: command, exit: exit, standardError: String(decoding: errorTail, as: UTF8.self))
            }
            return output
        } onCancel: {
            running.terminate()
        }
    }
}

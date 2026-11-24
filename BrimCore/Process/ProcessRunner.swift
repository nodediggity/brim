import Foundation

/// The one way Brim starts child processes: an absolute executable and an array of arguments, no shell, standard
/// input from the null device.
public final class ProcessRunner: Sendable {
    public struct NonZeroExit: Error, Hashable {
        public let command: [String]
        /// The signal's number when a signal ended the child.
        public let status: Int32
        /// The last 4 KiB of what the child wrote to standard error.
        public let standardError: String

        public init(command: [String], status: Int32, standardError: String) {
            self.command = command
            self.status = status
            self.standardError = standardError
        }
    }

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

    public init() {}

    /// The children started and not yet exited.
    public var runningCount: Int {
        registry.count
    }

    /// Sends SIGTERM to every child still running, without waiting for them or escalating.
    public func terminateAll() {
        registry.terminateAll()
    }

    /// Runs a command to the end and gives its standard output. `environment` is merged over Brim's own, the given
    /// values winning. When `timeout` passes, or the calling task is cancelled, the child is sent SIGTERM and the
    /// call throws at once, without waiting for the child to end.
    public func output(
        _ executable: String, _ arguments: [String], environment: [String: String] = [:], timeout: Duration
    ) async throws -> Data {
        let command = [executable] + arguments
        let running = try RunningProcess(executable, arguments, environment: environment, capturesStandardError: true, registry: registry)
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
    /// consumer stops or is cancelled, the child is sent SIGTERM and no error is reported. Lines not yet consumed
    /// are kept without limit.
    public func lines(_ executable: String, _ arguments: [String]) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let running: RunningProcess
            do {
                running = try RunningProcess(executable, arguments, environment: [:], capturesStandardError: false, registry: registry)
            } catch {
                continuation.finish(throwing: error)
                return
            }
            let reader = Task {
                var splitter = LineSplitter()
                for await chunk in running.standardOutput {
                    for line in splitter.append(chunk) {
                        continuation.yield(line)
                    }
                }
                if let last = splitter.finish() {
                    continuation.yield(last)
                }
                let status = await running.exitStatus()
                let failed = status != 0 && !Task.isCancelled
                continuation.finish(throwing: failed ? NonZeroExit(command: [executable] + arguments, status: status, standardError: "") : nil)
            }
            continuation.onTermination = { _ in
                reader.cancel()
                running.terminate()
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
            let status = await running.exitStatus()
            try Task.checkCancellation()
            guard status == 0 else {
                throw NonZeroExit(command: command, status: status, standardError: String(decoding: errorTail, as: UTF8.self))
            }
            return output
        } onCancel: {
            running.terminate()
        }
    }
}

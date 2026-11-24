import Foundation

/// A launched child whose output arrives as it is written. Each output stream ends at end-of-file, or shortly
/// after the child exits, whichever comes first, so a grandchild holding a pipe open can't hold up the caller.
/// `Process` isn't `Sendable`; after launch only its thread-safe members are used.
final class RunningProcess: @unchecked Sendable {
    /// How long to keep reading data still in a pipe after the child exits.
    private static let drainAfterExit: Duration = .milliseconds(150)

    let standardOutput: AsyncStream<Data>
    /// Absent when standard error is discarded.
    let standardError: AsyncStream<Data>?
    private let process = Process()
    private let termination: AsyncStream<Int32>

    init(
        _ executable: String, _ arguments: [String], environment: [String: String], capturesStandardError: Bool,
        registry: ProcessRegistry
    ) throws {
        let outputPipe = Pipe()
        let errorPipe = capturesStandardError ? Pipe() : nil
        let (standardOutput, stopOutput) = Self.read(outputPipe)
        let errorReading = errorPipe.map(Self.read)
        let stops = [stopOutput] + (errorReading.map { [$0.stop] } ?? [])
        let (termination, terminated) = AsyncStream<Int32>.makeStream(bufferingPolicy: .bufferingNewest(1))
        self.standardOutput = standardOutput
        self.standardError = errorReading?.stream
        self.termination = termination

        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if !environment.isEmpty {
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = outputPipe
        process.standardError = errorPipe ?? FileHandle.nullDevice
        process.terminationHandler = { [weak self] process in
            if let self {
                registry.remove(self)
            }
            terminated.yield(process.terminationStatus)
            terminated.finish()
            Task {
                try? await Task.sleep(for: Self.drainAfterExit)
                stops.forEach { $0() }
            }
        }
        // Added before launch, so a child that exits at once is removed after it was added, not before.
        registry.add(self)
        do {
            try process.run()
        } catch {
            registry.remove(self)
            stops.forEach { $0() }
            throw error
        }
    }

    /// The exit status; −1 if it can't be had.
    func exitStatus() async -> Int32 {
        for await status in termination {
            return status
        }
        return -1
    }

    func terminate() {
        if process.isRunning {
            process.terminate()
        }
    }

    private static func read(_ pipe: Pipe) -> (stream: AsyncStream<Data>, stop: @Sendable () -> Void) {
        let handle = pipe.fileHandleForReading
        let (stream, continuation) = AsyncStream<Data>.makeStream()
        let stop: @Sendable () -> Void = {
            handle.readabilityHandler = nil
            continuation.finish()
        }
        handle.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                stop()
            } else {
                continuation.yield(data)
            }
        }
        return (stream, stop)
    }
}

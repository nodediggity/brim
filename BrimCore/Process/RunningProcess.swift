import Foundation
import Synchronization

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
    private let termination: AsyncStream<Exit>
    private let gracePeriod: Duration
    private let exited = DispatchSemaphore(value: 0)
    /// The writing end of the child's standard input while it is open; absent when it reads the null device.
    private let input: Mutex<FileHandle?>

    struct Exit {
        let status: Int32
        let bySignal: Bool
    }

    init(
        _ executable: String, _ arguments: [String], environment: [String: String], capturesStandardError: Bool,
        keepsStandardInputOpen: Bool = false, gracePeriod: Duration, registry: ProcessRegistry
    ) throws {
        self.gracePeriod = gracePeriod
        let outputPipe = Pipe()
        let errorPipe = capturesStandardError ? Pipe() : nil
        let inputPipe = keepsStandardInputOpen ? Pipe() : nil
        input = Mutex(inputPipe?.fileHandleForWriting)
        let (standardOutput, stopOutput) = Self.read(outputPipe)
        let errorReading = errorPipe.map(Self.read)
        let stops = [stopOutput] + (errorReading.map { [$0.stop] } ?? [])
        let (termination, terminated) = AsyncStream<Exit>.makeStream(bufferingPolicy: .bufferingNewest(1))
        self.standardOutput = standardOutput
        self.standardError = errorReading?.stream
        self.termination = termination

        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if !environment.isEmpty {
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        }
        process.standardInput = inputPipe ?? FileHandle.nullDevice
        process.standardOutput = outputPipe
        process.standardError = errorPipe ?? FileHandle.nullDevice
        process.terminationHandler = { [weak self] process in
            if let self {
                registry.remove(self)
            }
            self?.closeStandardInput()
            self?.exited.signal()
            terminated.yield(Exit(status: process.terminationStatus, bySignal: process.terminationReason == .uncaughtSignal))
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
            closeStandardInput()
            throw error
        }
    }

    /// How the child ended; status −1 if that can't be had.
    func exit() async -> Exit {
        for await exit in termination {
            return exit
        }
        return Exit(status: -1, bySignal: false)
    }

    /// Closes standard input and sends SIGTERM, then SIGKILL if the child is still running once the grace period has
    /// passed.
    func terminate() {
        guard process.isRunning else { return }
        sendTerminate()
        Task { [self] in
            try? await Task.sleep(for: gracePeriod)
            kill()
        }
    }

    /// Closes standard input first: a child that can't be signalled, such as a sandboxed `simctl spawn`, can still be
    /// told to end by reading end of file.
    func sendTerminate() {
        closeStandardInput()
        if process.isRunning {
            process.terminate()
        }
    }

    /// Blocks until the child has exited or `deadline` has passed, and tells which.
    func waitForExit(until deadline: DispatchTime) -> Bool {
        exited.wait(timeout: deadline) == .success
    }

    private func closeStandardInput() {
        let handle = input.withLock { input in
            defer { input = nil }
            return input
        }
        try? handle?.close()
    }

    func kill() {
        if process.isRunning {
            Darwin.kill(process.processIdentifier, SIGKILL)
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

import Foundation

/// Receives probes' events over a Unix socket that only the user's own processes can use.
public actor ProbeServer: EventSource {
    public nonisolated let kind = Event.SourceKind.probe
    public nonisolated let events: AsyncStream<Event>
    /// Keeps the newest 16 values, so a consumer that falls behind loses the older ones.
    public nonisolated let healthUpdates: AsyncStream<SourceHealth>
    public private(set) var health = SourceHealth.idle

    private let path: String
    /// The actor runs on it, so the sockets' handlers, which run there too, can assume its isolation.
    private let queue = DispatchSerialQueue(label: "sh.brim.probe-server", qos: .userInitiated)
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private var listener: (any DispatchSourceRead)?
    private var failure: SourceHealth.Problem?

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    public init(path: String) {
        self.path = path
        (events, eventContinuation) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
        (healthUpdates, healthContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(16))
    }

    deinit {
        if let listener {
            listener.cancel()
            unlink(path)
        }
        eventContinuation.finish()
        healthContinuation.finish()
    }

    /// Listens afresh, closing what was open first; a failure is kept until the next start or stop.
    public func start() {
        close()
        do {
            listener = try listen()
            failure = nil
        } catch {
            failure = error.problem
        }
        updateHealth()
    }

    public func stop() {
        close()
        failure = nil
        updateHealth()
    }

    private func listen() throws(SetupFailure) -> any DispatchSourceRead {
        guard UnixSocket.address(path) != nil else { throw SetupFailure(.socketPathTooLong(path: path, limit: UnixSocket.maxPathLength)) }
        try prepareDirectory()
        try removeLeftoverSocket()
        let fd: Int32
        switch UnixSocket.listen(at: path) {
        case let .success(listening): fd = listening
        case let .failure(failure): throw SetupFailure(.socketNotSetUp(reason: failure.description))
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.assumeIsolated { $0.acceptPending(on: fd) } }
        source.setCancelHandler { Foundation.close(fd) }
        source.resume()
        return source
    }

    private func prepareDirectory() throws(SetupFailure) {
        let directory = (path as NSString).deletingLastPathComponent
        do {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            throw SetupFailure(.socketDirectoryNotCreated(directory: directory, reason: error.localizedDescription))
        }
        guard chmod(directory, 0o700) == 0 else { throw SetupFailure(.socketNotSetUp(reason: "\(UnixSocket.Failure("chmod")) on \(directory)")) }
    }

    /// One left by a Brim that crashed is removed; a live one belongs to another Brim, which taking it would cut off.
    private func removeLeftoverSocket() throws(SetupFailure) {
        guard FileManager.default.fileExists(atPath: path) else { return }
        if case let .success(fd) = UnixSocket.connect(to: path) {
            Foundation.close(fd)
            throw SetupFailure(.anotherBrimListening(path: path))
        }
        guard unlink(path) == 0 else { throw SetupFailure(.socketNotSetUp(reason: UnixSocket.Failure("unlink").description)) }
    }

    private func acceptPending(on listener: Int32) {
        while let fd = UnixSocket.accept(on: listener) {
            Foundation.close(fd)
        }
    }

    private func close() {
        guard let listener else { return }
        listener.cancel()
        self.listener = nil
        unlink(path)
    }

    private func updateHealth() {
        let new: SourceHealth = if let failure { .failed(failure) } else if listener == nil { .idle } else { .running }
        guard new != health else { return }
        health = new
        healthContinuation.yield(new)
    }
}

private struct SetupFailure: Error {
    let problem: SourceHealth.Problem

    init(_ problem: SourceHealth.Problem) {
        self.problem = problem
    }
}

import Foundation

/// Receives probes' events over a Unix socket that only the user's own processes can use.
public actor ProbeServer: EventSource {
    /// A probe never sends a line this long; a connection that does is closed.
    private static let maxLineLength = 1 << 20

    public nonisolated let kind = Event.SourceKind.probe
    public nonisolated let events: AsyncStream<Event>
    /// Keeps the newest 16 values, so a consumer that falls behind loses the older ones.
    public nonisolated let healthUpdates: AsyncStream<SourceHealth>
    public private(set) var health = SourceHealth.idle

    private let path: String
    /// Brim's own directory is made private even when it exists; another only when Brim creates it.
    private let ownsDirectory: Bool
    private let user: uid_t
    private let now: @Sendable () -> Date
    /// The actor runs on it, so the sockets' handlers, which run there too, can assume its isolation.
    private let queue = DispatchSerialQueue(label: "sh.brim.probe-server", qos: .userInitiated)
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private var listener: (any DispatchSourceRead)?
    private var acceptingPaused = false
    private var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    /// In the order they connected.
    private var connections: [Connection] = []
    private var failure: SourceHealth.Problem?
    private var hostContextSize: Int?

    /// Touched only on the server's queue, by the actor and its sockets' handlers; the deinit, which runs once nothing else can, only cancels its source.
    private final class Connection: @unchecked Sendable {
        let fd: Int32
        let source: any DispatchSourceRead
        var pending = Data()
        var unreadableLines = 0
        var origin: Event.Origin?
        /// Started and not yet ended, in start order.
        var openSessions: [SessionID] = []
        var status: Event.ProbeStatus?

        init(fd: Int32, source: any DispatchSourceRead) {
            self.fd = fd
            self.source = source
        }

        var app: String? { origin?.process ?? origin?.bundleID }
    }

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    public init(path: String, ownsDirectory: Bool = true, user: uid_t = geteuid(), now: @escaping @Sendable () -> Date = Date.init) {
        self.path = path
        self.ownsDirectory = ownsDirectory
        self.user = user
        self.now = now
        (events, eventContinuation) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
        (healthUpdates, healthContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(16))
    }

    deinit {
        if let listener {
            listener.cancel()
            if acceptingPaused { listener.resume() }
            unlink(path)
        }
        for connection in connections { connection.source.cancel() }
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

    /// Stops before returning, for quitting, which can't wait for `stop()`; not to be called on the server's own queue.
    public nonisolated func stopNow() {
        queue.sync { assumeIsolated { $0.stop() } }
    }

    public func setHostContextSize(_ size: Int?) {
        hostContextSize = size
    }

    private func listen() throws(SetupFailure) -> any DispatchSourceRead {
        guard let address = UnixSocket.address(path) else { throw SetupFailure(.socketPathTooLong(path: path, limit: UnixSocket.maxPathLength)) }
        try prepareDirectory()
        try removeLeftoverSocket(at: address)
        let fd: Int32
        switch UnixSocket.listen(at: address, path: path) {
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
        guard ownsDirectory else { return }
        do {
            try UnixSocket.makePrivate(directory)
        } catch {
            throw SetupFailure(.socketNotSetUp(reason: "\(error) on \(directory)"))
        }
    }

    /// One left by a Brim that crashed is removed; a live one belongs to another Brim, which taking it would cut off.
    private func removeLeftoverSocket(at address: sockaddr_un) throws(SetupFailure) {
        guard let isSocket = UnixSocket.isSocket(at: path) else { return }
        guard isSocket else { throw SetupFailure(.socketPathTaken(path: path)) }
        if case let .success(fd) = UnixSocket.connect(to: address) {
            Foundation.close(fd)
            throw SetupFailure(.anotherBrimListening(path: path))
        }
        do {
            try UnixSocket.remove(at: path)
        } catch {
            throw SetupFailure(.socketNotSetUp(reason: error.description))
        }
    }

    private func acceptPending(on listener: Int32) {
        do {
            while let fd = try UnixSocket.accept(on: listener) { admit(fd) }
        } catch {
            if error.code == EMFILE || error.code == ENFILE { pauseAccepting() }
        }
    }

    private func admit(_ fd: Int32) {
        // The directory is private already; this is the second check.
        guard UnixSocket.peerUser(of: fd) == user else {
            Foundation.close(fd)
            return
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        let connection = Connection(fd: fd, source: source)
        source.setEventHandler { [weak self] in self?.assumeIsolated { $0.receive(on: connection) } }
        source.setCancelHandler { Foundation.close(fd) }
        connections.append(connection)
        source.resume()
    }

    /// Out of descriptors, the connection stays waiting and the listener would fire again at once, so it rests a second.
    private func pauseAccepting() {
        guard let listener, !acceptingPaused else { return }
        listener.suspend()
        acceptingPaused = true
        queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.assumeIsolated { $0.resumeAccepting() } }
    }

    private func resumeAccepting() {
        guard let listener, acceptingPaused else { return }
        acceptingPaused = false
        listener.resume()
    }

    private func receive(on connection: Connection) {
        defer { updateHealth() }
        while true {
            let count = read(connection.fd, &buffer, buffer.count)
            if count > 0 {
                let chunk = buffer[0..<count]
                connection.pending.append(contentsOf: chunk)
                let linesFit = !chunk.contains(UInt8(ascii: "\n")) || decodeLines(on: connection)
                // A probe never sends a line this long, so it's cut off before reading on.
                guard linesFit, connection.pending.count <= Self.maxLineLength else { return disconnect(connection) }
            } else if count < 0, errno == EINTR {
                continue
            } else if count < 0, errno == EAGAIN {
                return
            } else {
                // A line the probe didn't finish is dropped.
                decodeLines(on: connection)
                return disconnect(connection)
            }
        }
    }

    /// Decodes every complete line, an unfinished one waiting for the rest; `false` at a line too long, leaving those after it.
    @discardableResult
    private func decodeLines(on connection: Connection) -> Bool {
        guard let last = connection.pending.lastIndex(of: UInt8(ascii: "\n")) else { return true }
        let complete = connection.pending[..<last]
        connection.pending = Data(connection.pending[(last + 1)...])
        for line in complete.split(separator: UInt8(ascii: "\n")) {
            guard line.count <= Self.maxLineLength else { return false }
            do {
                let event = withHostContextSize(try EventMapper.map(Data(line)))
                track(event, on: connection)
                eventContinuation.yield(event)
            } catch {
                connection.unreadableLines += 1
            }
        }
        return true
    }

    /// The probe's own lookup in the app can keep coming up empty, and simulator sessions run on the host's model.
    private func withHostContextSize(_ event: Event) -> Event {
        guard let hostContextSize, case var .requestCompleted(completed) = event.payload, completed.contextSize == nil else { return event }
        completed.contextSize = hostContextSize
        var sized = event
        sized.payload = .requestCompleted(completed)
        return sized
    }

    private func track(_ event: Event, on connection: Connection) {
        connection.origin = event.origin
        switch event.payload {
        case let .sessionStarted(started) where !connection.openSessions.contains(started.session):
            connection.openSessions.append(started.session)
        case let .sessionEnded(ended):
            connection.openSessions.removeAll { $0 == ended.session }
        case let .probeStatus(status):
            // Every status carries the probe's current state, a report of dropped events included.
            connection.status = status
        default:
            break
        }
    }

    private func disconnect(_ connection: Connection) {
        end(connection)
        connections.removeAll { $0 === connection }
        updateHealth()
    }

    /// Nothing will report the sessions it didn't end any more, so they're ended for it.
    private func end(_ connection: Connection) {
        connection.source.cancel()
        guard let origin = connection.origin else { return }
        let time = now().millisecondsSince1970
        for session in connection.openSessions {
            eventContinuation.yield(Event(timestamp: time, source: .probe, origin: origin, payload: .sessionEnded(.init(session: session))))
        }
    }

    private func close() {
        connections.forEach(end)
        connections = []
        guard let listener else { return }
        listener.cancel()
        // A suspended source runs its cancel handler, which closes the socket, only once resumed.
        resumeAccepting()
        self.listener = nil
        unlink(path)
    }

    private func updateHealth() {
        let unreadableLines = connections.reduce(0) { $0 + $1.unreadableLines }
        let new: SourceHealth =
            if let failure { .failed(failure) }
            else if listener == nil { .idle }
            else if let probe = connections.first(where: { $0.status?.state == .degraded }) {
                .degraded(.probeDegraded(app: probe.app, detail: probe.status?.detail))
            } else if let probe = connections.first(where: { $0.status?.state == .disabled }) {
                .degraded(.probeOff(app: probe.app, detail: probe.status?.detail))
            } else if unreadableLines > 0 { .degraded(.unreadableProbeLines(count: unreadableLines)) }
            else { .running }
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

import Foundation

/// The probe's end of the connection to Brim, which never blocks the app.
///
/// All its state is on its own serial queue: `send` only hands the event over and returns.
public final class ProbeClient: @unchecked Sendable {
    /// The wait before an attempt to connect, counted from 1.
    public typealias Backoff = @Sendable (_ attempt: Int) -> Duration
    /// The status report of the drops given. Called on the client's queue, so it must not call back into the client.
    public typealias StatusReport = @Sendable (_ dropped: Int) -> ProbeEvent
    /// Told when the connection comes up or goes down, not of every failed retry. Called on the client's queue, so it must
    /// not call back into the client.
    public typealias StateHandler = @Sendable (ConnectionChange) -> Void

    public static let defaultCapacity = 1_024
    /// The longest line Brim takes, without its newline; Brim closes the connection on a longer one.
    public static let maxLineLength = 1 << 20
    /// 0.25, 0.5, 1, 2, 4, then 5 s.
    public static let defaultBackoff: Backoff = { attempt in
        .milliseconds(min(5_000, 250 << min(max(attempt - 1, 0), 5)))
    }

    /// What the client holds and has sent.
    public struct Statistics: Hashable, Sendable {
        public var isConnected: Bool
        /// Events not yet fully written, a partly written one included.
        public var queued: Int
        /// Events fully written; status reports aren't counted.
        public var sent: Int
        /// Events dropped and not yet reported.
        public var droppedSinceReport: Int

        public init(isConnected: Bool, queued: Int, sent: Int, droppedSinceReport: Int) {
            self.isConnected = isConnected
            self.queued = queued
            self.sent = sent
            self.droppedSinceReport = droppedSinceReport
        }
    }

    /// The connection coming up, with the drops it reports, or going down, with the failure and its errno.
    public enum ConnectionChange: Hashable, Sendable {
        case connected(dropped: Int)
        case disconnected(reason: String)
    }

    /// A line to write; a status report carries the drops it reports, acknowledged once it's written.
    private struct Line {
        var data: Data
        var reportedDrops: Int?
    }

    private let path: String
    private let backoff: Backoff
    private let statusReport: StatusReport
    private let stateHandler: StateHandler?
    private let queue = DispatchQueue(label: "sh.brim.probe.client", qos: .utility)
    private var buffer: DropOldestBuffer<Data>
    /// Written before the buffer, and kept out of it so it never drops an event.
    private var pendingReport: Line?
    /// An event cut off by a lost connection, resent whole after the next connection's report.
    private var resend: Data?
    /// The line being written; it leaves the buffer before its first byte goes out, so a drop never cuts a line.
    private var current: Line?
    /// Bytes of `current` already written.
    private var written = 0
    private var fd: Int32 = -1
    /// The connection's, made when the socket first fills, and resumed only while waiting for room.
    private var writeSource: (any DispatchSourceWrite)?
    private var isWaitingForRoom = false
    /// Failures since an event's line was last written whole, so a Brim that accepts and closes can't make the client spin.
    private var attempt = 0
    private var retryPending = false
    private var hasConnected = false
    private var toldConnected: Bool?
    private var sent = 0
    private var isClosed = false

    public init(
        path: String, capacity: Int = defaultCapacity, backoff: @escaping Backoff = defaultBackoff, statusReport: @escaping StatusReport,
        stateHandler: StateHandler? = nil
    ) {
        self.path = path
        self.backoff = backoff
        self.statusReport = statusReport
        self.stateHandler = stateHandler
        buffer = DropOldestBuffer(capacity: capacity)
    }

    deinit {
        // A pending retry holds the client, so none is left here.
        disconnect()
    }

    /// Queues the event and returns at once.
    public func send(_ event: ProbeEvent) {
        queue.async {
            guard !self.isClosed, let line = try? ProbeEventEncoder.encode(event) else { return }
            if line.count - 1 <= Self.maxLineLength {
                self.buffer.append(line)
            } else {
                self.buffer.recordDrop()
            }
            self.pump()
        }
    }

    public func statistics() -> Statistics {
        queue.sync {
            let inFlight = (current.map { $0.reportedDrops == nil ? 1 : 0 } ?? 0) + (resend == nil ? 0 : 1)
            return Statistics(isConnected: fd >= 0, queued: buffer.count + inFlight, sent: sent, droppedSinceReport: buffer.dropped)
        }
    }

    /// Disconnects and discards what's queued; later sends do nothing.
    public func close() {
        queue.sync {
            isClosed = true
            disconnect()
            resend = nil
            while buffer.removeFirst() != nil {}
        }
    }

    private func pump() {
        guard !isClosed, current != nil || resend != nil || !buffer.isEmpty || buffer.dropped > 0 else { return }
        if fd < 0 {
            guard !retryPending else { return }
            connect()
            guard fd >= 0 else { return }
        }
        if !isWaitingForRoom { flush() }
    }

    private func connect() {
        switch ProbeSocket.connect(to: path) {
        case .success(let socket):
            fd = socket
            let dropped = buffer.dropped
            if dropped > 0 || hasConnected { pendingReport = report() }
            hasConnected = true
            tell(.connected(dropped: dropped))
        case .failure(let failure):
            attempt += 1
            tell(.disconnected(reason: failure.description))
            scheduleRetry()
        }
    }

    private func scheduleRetry() {
        guard !retryPending else { return }
        retryPending = true
        let delay = backoff(attempt)
        let nanoseconds = delay.components.seconds * 1_000_000_000 + delay.components.attoseconds / 1_000_000_000
        queue.asyncAfter(deadline: .now() + .nanoseconds(Int(nanoseconds))) {
            self.retryPending = false
            self.pump()
        }
    }

    /// Writes the report, a line to resend, then queued lines, until none is left or the socket is full.
    private func flush() {
        while let line = current ?? nextLine() {
            current = line
            let result = line.data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress! + written, $0.count - written) }
            if result >= 0 {
                written += result
                if written == line.data.count {
                    if let reported = line.reportedDrops {
                        buffer.acknowledgeDropped(reported)
                    } else {
                        sent += 1
                        attempt = 0
                    }
                    current = nil
                    written = 0
                }
                continue
            }
            let code = errno
            switch code {
            case EINTR:
                continue
            case EAGAIN:
                waitUntilWritable()
            default:
                disconnect()
                attempt += 1
                tell(.disconnected(reason: ProbeSocket.Failure("write", code: code).description))
                scheduleRetry()
            }
            return
        }
    }

    /// Brim closing its end counts as writable, and the write then fails.
    private func waitUntilWritable() {
        if writeSource == nil {
            let source = DispatchSource.makeWriteSource(fileDescriptor: fd, queue: queue)
            source.setEventHandler { [weak self] in
                guard let self else { return }
                self.writeSource?.suspend()
                self.isWaitingForRoom = false
                self.flush()
            }
            // Dispatch may watch the descriptor until the source is cancelled, so it's closed only then.
            let fd = fd
            source.setCancelHandler { Darwin.close(fd) }
            writeSource = source
        }
        isWaitingForRoom = true
        writeSource?.resume()
    }

    private func nextLine() -> Line? {
        if let report = pendingReport {
            pendingReport = nil
            return report
        }
        if let data = resend {
            resend = nil
            return Line(data: data)
        }
        if let data = buffer.removeFirst() {
            return Line(data: data)
        }
        // Drops made while connected wait for the queue to drain, so a report doesn't go between every line under load.
        return buffer.dropped > 0 ? report() : nil
    }

    private func report() -> Line? {
        let dropped = buffer.dropped
        return (try? ProbeEventEncoder.encode(statusReport(dropped))).map { Line(data: $0, reportedDrops: dropped) }
    }

    private func tell(_ change: ConnectionChange) {
        let isConnected = if case .connected = change { true } else { false }
        guard toldConnected != isConnected else { return }
        toldConnected = isConnected
        stateHandler?(change)
    }

    /// A report is built again for the next connection; an event is kept and resent after it.
    private func disconnect() {
        if let line = current, line.reportedDrops == nil { resend = line.data }
        current = nil
        pendingReport = nil
        written = 0
        guard fd >= 0 else { return }
        if let source = writeSource {
            source.cancel()
            // A suspended source must be resumed to be released, and to run its cancel handler.
            if !isWaitingForRoom { source.resume() }
            writeSource = nil
            isWaitingForRoom = false
        } else {
            Darwin.close(fd)
        }
        fd = -1
    }
}

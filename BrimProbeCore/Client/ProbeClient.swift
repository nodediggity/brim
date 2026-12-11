import Foundation

/// The probe's end of the connection to Brim, which never blocks the app.
///
/// All its state is on its own serial queue: `send` only hands the event over and returns.
public final class ProbeClient: @unchecked Sendable {
    public typealias Backoff = @Sendable (_ attempt: Int) -> Duration
    /// The status report sent first on a reconnection or after drops, given the drops it reports.
    public typealias StatusReport = @Sendable (_ dropped: Int) -> ProbeEvent

    public static let defaultCapacity = 1_024
    /// 0.25, 0.5, 1, 2, 4, then 5 s: a failed connect costs microseconds, and Brim started after the app should hear from it within seconds.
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

    /// A line to write; a status report carries the drops it reports, acknowledged once it's written.
    private struct Line {
        var data: Data
        var reportedDrops: Int?
    }

    private let path: String
    private let backoff: Backoff
    private let statusReport: StatusReport
    private let queue = DispatchQueue(label: "sh.brim.probe.client", qos: .utility)
    private var buffer: DropOldestBuffer<Data>
    /// Written before the buffer, and kept out of it so it never drops an event.
    private var pendingReport: Line?
    /// The line being written; it leaves the buffer before its first byte goes out, so a drop never cuts a line.
    private var current: Line?
    /// Bytes of `current` already written.
    private var written = 0
    private var fd: Int32 = -1
    /// Failures in a row.
    private var attempt = 0
    private var retryPending = false
    private var sent = 0
    private var isClosed = false

    public init(path: String, capacity: Int = defaultCapacity, backoff: @escaping Backoff = defaultBackoff, statusReport: @escaping StatusReport) {
        self.path = path
        self.backoff = backoff
        self.statusReport = statusReport
        buffer = DropOldestBuffer(capacity: capacity)
    }

    deinit {
        if fd >= 0 { Darwin.close(fd) }
    }

    /// Queues the event and returns at once.
    public func send(_ event: ProbeEvent) {
        queue.async {
            guard !self.isClosed, let line = try? ProbeEventEncoder.encode(event) else { return }
            self.buffer.append(line)
            self.pump()
        }
    }

    public func statistics() -> Statistics {
        queue.sync {
            let inFlight = current.map { $0.reportedDrops == nil ? 1 : 0 } ?? 0
            return Statistics(isConnected: fd >= 0, queued: buffer.count + inFlight, sent: sent, droppedSinceReport: buffer.dropped)
        }
    }

    /// Disconnects and discards what's queued; later sends do nothing.
    public func close() {
        queue.sync {
            isClosed = true
            disconnect()
            while buffer.removeFirst() != nil {}
        }
    }

    private func pump() {
        guard !isClosed, current != nil || !buffer.isEmpty else { return }
        if fd < 0 {
            guard !retryPending else { return }
            connect()
            guard fd >= 0 else { return }
        }
        flush()
    }

    private func connect() {
        switch ProbeSocket.connect(to: path) {
        case let .success(socket):
            fd = socket
            let dropped = buffer.dropped
            if dropped > 0, let data = try? ProbeEventEncoder.encode(statusReport(dropped)) {
                pendingReport = Line(data: data, reportedDrops: dropped)
            }
        case .failure:
            attempt += 1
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

    /// Writes the report, then queued lines, until none is left.
    private func flush() {
        while let line = current ?? nextLine() {
            current = line
            let result = line.data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress! + written, $0.count - written) }
            guard result >= 0 else {
                disconnect()
                return
            }
            written += result
            if written == line.data.count {
                if let reported = line.reportedDrops { buffer.acknowledgeDropped(reported) } else { sent += 1 }
                current = nil
                written = 0
            }
        }
    }

    private func nextLine() -> Line? {
        if let report = pendingReport {
            pendingReport = nil
            return report
        }
        return buffer.removeFirst().map { Line(data: $0) }
    }

    private func disconnect() {
        current = nil
        pendingReport = nil
        written = 0
        guard fd >= 0 else { return }
        Darwin.close(fd)
        fd = -1
    }
}

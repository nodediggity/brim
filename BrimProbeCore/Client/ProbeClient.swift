import Foundation

/// The probe's end of the connection to Brim, which never blocks the app.
///
/// All its state is on its own serial queue: `send` only hands the event over and returns.
public final class ProbeClient: @unchecked Sendable {
    public typealias Backoff = @Sendable (_ attempt: Int) -> Duration
    /// The status report sent first on a reconnection or after drops, given the drops it reports.
    public typealias StatusReport = @Sendable (_ dropped: Int) -> ProbeEvent

    public static let defaultCapacity = 1_024
    public static let defaultBackoff: Backoff = { _ in .zero }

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

    private let path: String
    private let queue = DispatchQueue(label: "sh.brim.probe.client", qos: .utility)
    private var buffer: DropOldestBuffer<Data>
    /// The line being written; it leaves the buffer before its first byte goes out, so a drop never cuts a line.
    private var current: Data?
    /// Bytes of `current` already written.
    private var written = 0
    private var fd: Int32 = -1
    private var sent = 0
    private var isClosed = false

    public init(path: String, capacity: Int = defaultCapacity, backoff: @escaping Backoff = defaultBackoff, statusReport: @escaping StatusReport) {
        self.path = path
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
            Statistics(isConnected: fd >= 0, queued: buffer.count + (current == nil ? 0 : 1), sent: sent, droppedSinceReport: buffer.dropped)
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
        guard current != nil || !buffer.isEmpty else { return }
        if fd < 0 {
            guard case let .success(socket) = ProbeSocket.connect(to: path) else { return }
            fd = socket
        }
        flush()
    }

    /// Writes queued lines until none is left.
    private func flush() {
        while let line = current ?? buffer.removeFirst() {
            current = line
            let result = line.withUnsafeBytes { Darwin.write(fd, $0.baseAddress! + written, $0.count - written) }
            guard result >= 0 else {
                disconnect()
                return
            }
            written += result
            if written == line.count {
                current = nil
                written = 0
                sent += 1
            }
        }
    }

    private func disconnect() {
        current = nil
        written = 0
        guard fd >= 0 else { return }
        Darwin.close(fd)
        fd = -1
    }
}

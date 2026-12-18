import Darwin
import Dispatch

/// The probe's side of a Unix socket.
final class ProbeSocket: ProbeConnection {
    private let fd: Int32
    private let queue: DispatchQueue
    /// Made when the socket first fills, and resumed only while waiting for room.
    private var writeSource: (any DispatchSourceWrite)?
    private var isWaitingForRoom = false
    private var whenWritable: (() -> Void)?
    private var isClosed = false

    private init(fd: Int32, queue: DispatchQueue) {
        self.fd = fd
        self.queue = queue
    }

    /// A non-blocking socket connected to `path`, which never raises `SIGPIPE`, watched on `queue`. Never waits: a listener
    /// that can't take the connection at once is a failure, to be tried again.
    static func connect(to path: String, on queue: DispatchQueue) -> Result<any ProbeConnection, ProbeConnectionFailure> {
        let bytes = Array(path.utf8)
        guard bytes.count <= ProbeSocketPath.maxLength else { return .failure(ProbeConnectionFailure("connect", code: ENAMETOOLONG)) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return .failure(ProbeConnectionFailure("socket")) }
        var on: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            return .failure(closing(fd, ProbeConnectionFailure("setsockopt")))
        }
        guard fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) == 0 else {
            return .failure(closing(fd, ProbeConnectionFailure("fcntl")))
        }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { return .failure(closing(fd, ProbeConnectionFailure("connect"))) }
        return .success(ProbeSocket(fd: fd, queue: queue))
    }

    func write(_ bytes: UnsafeRawBufferPointer) -> Result<Int, ProbeConnectionFailure> {
        while true {
            let written = Darwin.write(fd, bytes.baseAddress!, bytes.count)
            if written >= 0 { return .success(written) }
            let code = errno
            if code != EINTR { return .failure(ProbeConnectionFailure("write", code: code)) }
        }
    }

    /// Brim closing its end counts as writable, and the write then fails.
    func whenWritable(_ handler: @escaping () -> Void) {
        if writeSource == nil {
            let source = DispatchSource.makeWriteSource(fileDescriptor: fd, queue: queue)
            source.setEventHandler { [weak self] in
                guard let self else { return }
                writeSource?.suspend()
                isWaitingForRoom = false
                let handler = whenWritable
                whenWritable = nil
                handler?()
            }
            // Dispatch may watch the descriptor until the source is cancelled, so it's closed only then.
            let fd = fd
            source.setCancelHandler { Darwin.close(fd) }
            writeSource = source
        }
        whenWritable = handler
        isWaitingForRoom = true
        writeSource?.resume()
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        whenWritable = nil
        if let source = writeSource {
            source.cancel()
            // A suspended source must be resumed to be released, and to run its cancel handler.
            if !isWaitingForRoom { source.resume() }
            writeSource = nil
            isWaitingForRoom = false
        } else {
            Darwin.close(fd)
        }
    }

    private static func closing(_ fd: Int32, _ failure: ProbeConnectionFailure) -> ProbeConnectionFailure {
        Darwin.close(fd)
        return failure
    }
}

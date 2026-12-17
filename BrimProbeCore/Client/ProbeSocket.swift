import Darwin

/// The probe's side of a Unix socket.
enum ProbeSocket {
    /// A failed system call and its `errno`.
    struct Failure: Error, CustomStringConvertible {
        let call: String
        let code: Int32

        init(_ call: String, code: Int32 = errno) {
            self.call = call
            self.code = code
        }

        var description: String { "\(call): \(String(cString: strerror(code))) (errno \(code))" }
    }

    /// A non-blocking socket connected to `path`, which never raises `SIGPIPE`. Never waits: a listener that can't take the
    /// connection at once is a failure, to be tried again.
    static func connect(to path: String) -> Result<Int32, Failure> {
        let bytes = Array(path.utf8)
        guard bytes.count <= ProbeSocketPath.maxLength else { return .failure(Failure("connect", code: ENAMETOOLONG)) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return .failure(Failure("socket")) }
        var on: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            return .failure(closing(fd, Failure("setsockopt")))
        }
        guard fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) == 0 else { return .failure(closing(fd, Failure("fcntl"))) }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { return .failure(closing(fd, Failure("connect"))) }
        return .success(fd)
    }

    private static func closing(_ fd: Int32, _ failure: Failure) -> Failure {
        close(fd)
        return failure
    }
}

import Foundation

/// Unix-domain stream sockets, non-blocking and never raising `SIGPIPE`.
enum UnixSocket {
    /// `sun_path` holds 104 bytes, the terminating NUL included.
    static let maxPathLength = MemoryLayout.size(ofValue: sockaddr_un().sun_path) - 1

    /// A failed system call: which one, and `errno`.
    struct Failure: Error, CustomStringConvertible {
        let call: String
        let code: Int32

        init(_ call: String, code: Int32 = errno) {
            self.call = call
            self.code = code
        }

        var description: String { "\(call): \(String(cString: strerror(code))) (errno \(code))" }
    }

    /// `nil` when the path is empty or doesn't fit.
    static func address(_ path: String) -> sockaddr_un? {
        let bytes = Array(path.utf8)
        guard !bytes.isEmpty, bytes.count <= maxPathLength else { return nil }
        var address = sockaddr_un()
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return address
    }

    /// Binds a socket at `address`, which is `path`'s, that only its owner may use, and listens on it.
    static func listen(at address: sockaddr_un, path: String) -> Result<Int32, Failure> {
        makeSocket().flatMap { fd in
            guard call(fd, address, Foundation.bind) == 0 else { return closing(fd, Failure("bind")) }
            guard chmod(path, 0o600) == 0 else { return closing(fd, Failure("chmod"), unlinking: path) }
            guard Foundation.listen(fd, 16) == 0 else { return closing(fd, Failure("listen"), unlinking: path) }
            return .success(fd)
        }
    }

    /// Never waits: a listener that can't accept at once counts as a failure.
    static func connect(to address: sockaddr_un) -> Result<Int32, Failure> {
        makeSocket().flatMap { fd in
            call(fd, address, Foundation.connect) == 0 ? .success(fd) : closing(fd, Failure("connect"))
        }
    }

    /// The next connection waiting, or `nil` when there's none.
    static func accept(on listener: Int32) throws(Failure) -> Int32? {
        let fd = Foundation.accept(listener, nil, nil)
        guard fd >= 0 else {
            guard errno == EAGAIN else { throw Failure("accept") }
            return nil
        }
        return try configure(fd).get()
    }

    /// Whether what's at `path` is a socket, or `nil` when there's nothing.
    static func isSocket(at path: String) -> Bool? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return info.st_mode & S_IFMT == S_IFSOCK
    }

    static func remove(at path: String) throws(Failure) {
        guard unlink(path) == 0 else { throw Failure("unlink") }
    }

    /// Makes `directory` usable by its owner alone.
    static func makePrivate(_ directory: String) throws(Failure) {
        guard chmod(directory, 0o700) == 0 else { throw Failure("chmod") }
    }

    /// `nil` when the system can't tell.
    static func peerUser(of fd: Int32) -> uid_t? {
        var user: uid_t = 0
        var group: gid_t = 0
        return getpeereid(fd, &user, &group) == 0 ? user : nil
    }

    private static func makeSocket() -> Result<Int32, Failure> {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return .failure(Failure("socket")) }
        return configure(fd)
    }

    private static func configure(_ fd: Int32) -> Result<Int32, Failure> {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        guard fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) == 0 else { return closing(fd, Failure("fcntl")) }
        return .success(fd)
    }

    private static func call(_ fd: Int32, _ address: sockaddr_un, _ function: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var address = address
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { function(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    /// The failure is taken before closing, which may change `errno`.
    private static func closing(_ fd: Int32, _ failure: Failure, unlinking path: String? = nil) -> Result<Int32, Failure> {
        close(fd)
        if let path { unlink(path) }
        return .failure(failure)
    }
}

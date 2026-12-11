import BrimCore
import Foundation

/// Sends `events` to the probe server at `path` as a probe would, on a connection kept open until `close`.
final class ProbeConnection {
    private let fd: Int32

    init?(path: String) {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else {
            Foundation.close(fd)
            return nil
        }
        self.fd = fd
    }

    deinit { Foundation.close(fd) }

    func send(_ events: [Event]) throws {
        let data = try EventEncoder.encode(events)
        _ = data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    }
}

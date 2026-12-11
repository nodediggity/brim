import Foundation
import XCTest

/// A listening socket standing in for Brim, which the tests accept and read on.
final class TestListener {
    let path: String
    private let fd: Int32

    init(path: String) throws {
        self.path = path
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(path.utf8)) }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, listen(fd, 16) == 0 else {
            let code = errno
            Darwin.close(fd)
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    deinit {
        Darwin.close(fd)
        unlink(path)
    }

    /// The next connection, or `nil` when none comes within `timeout`.
    func accept(timeout: Duration = .seconds(1)) -> TestConnection? {
        guard wait(for: fd, timeout: timeout) else { return nil }
        let connection = Darwin.accept(fd, nil, nil)
        return connection >= 0 ? TestConnection(fd: connection) : nil
    }
}

/// Brim's end of one connection.
final class TestConnection {
    private var fd: Int32
    private var pending = Data()

    init(fd: Int32) {
        self.fd = fd
    }

    deinit { close() }

    /// Reads until `count` whole lines have come, or `timeout` passes; each line keeps its newline.
    func readLines(_ count: Int, timeout: Duration = .seconds(2)) -> [Data] {
        let deadline = ContinuousClock.now + timeout
        var lines: [Data] = []
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while lines.count < count {
            if let newline = pending.firstIndex(of: UInt8(ascii: "\n")) {
                lines.append(pending[pending.startIndex...newline])
                pending = pending[(newline + 1)...]
                continue
            }
            let left = deadline - ContinuousClock.now
            guard left > .zero, wait(for: fd, timeout: left) else { break }
            let read = Darwin.read(fd, &buffer, buffer.count)
            guard read > 0 else { break }
            pending.append(contentsOf: buffer[..<read])
        }
        return lines.map { Data($0) }
    }

    /// Up to `count` bytes, as soon as any have come within `timeout`.
    func readBytes(_ count: Int, timeout: Duration = .seconds(2)) -> Data {
        var buffer = [UInt8](repeating: 0, count: count)
        guard wait(for: fd, timeout: timeout) else { return Data() }
        let read = Darwin.read(fd, &buffer, count)
        return read > 0 ? Data(buffer[..<read]) : Data()
    }

    /// Whether the client closed its end within `timeout`, reading whatever it sent before.
    func readToTheEnd(timeout: Duration = .seconds(2)) -> Bool {
        let deadline = ContinuousClock.now + timeout
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            let left = deadline - ContinuousClock.now
            guard left > .zero, wait(for: fd, timeout: left) else { return false }
            let read = Darwin.read(fd, &buffer, buffer.count)
            guard read > 0 else { return read == 0 }
        }
    }

    /// Whether the client closed its end within `timeout`, with nothing more sent.
    func isClosedByClient(timeout: Duration = .seconds(1)) -> Bool {
        guard wait(for: fd, timeout: timeout) else { return false }
        var byte: UInt8 = 0
        return Darwin.read(fd, &byte, 1) == 0
    }

    func close() {
        guard fd >= 0 else { return }
        Darwin.close(fd)
        fd = -1
    }
}

/// Whether `fd` has something to read, or a connection to accept, within `timeout`.
private func wait(for fd: Int32, timeout: Duration) -> Bool {
    var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
    let milliseconds = Int32(timeout.components.seconds * 1_000 + timeout.components.attoseconds / 1_000_000_000_000_000)
    return poll(&descriptor, 1, max(milliseconds, 1)) == 1
}

extension XCTestCase {
    /// A path for a socket in a new directory under `/tmp`, short enough for a socket, removed when the test ends.
    func makeSocketPath() throws -> String {
        let directory = URL(fileURLWithPath: "/tmp/brimp-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory.appending(path: "probe.sock").path
    }

    /// Waits up to `timeout` for `condition`, checking every 10 ms.
    nonisolated func eventually(timeout: Duration = .seconds(2), _ condition: () -> Bool) -> Bool {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return true
    }
}

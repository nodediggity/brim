import BrimCore
import Foundation
import XCTest

extension XCTestCase {
    /// A new directory under `/tmp`, short enough for a socket path, removed when the test ends.
    func makeSocketDirectory() throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/brim-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }

    /// A server for `<a socket directory>/Brim/probe.sock`, not yet started.
    @MainActor
    func makeProbeServer(now: Date = Date(), file: StaticString = #filePath, line: UInt = #line) throws -> (sut: ProbeServer, path: String) {
        let path = try makeSocketDirectory().appending(path: "Brim/probe.sock").path
        let sut = ProbeServer(path: path, now: { now })
        trackServerForMemoryLeaks(sut, file: file, line: line)
        return (sut, path)
    }

    /// A server already listening, for `<a socket directory>/Brim/probe.sock`.
    @MainActor
    func makeListeningProbeServer(now: Date = Date(), file: StaticString = #filePath, line: UInt = #line) async throws -> (
        sut: ProbeServer, path: String
    ) {
        let (sut, path) = try makeProbeServer(now: now, file: file, line: line)
        await sut.start()
        return (sut, path)
    }

    /// Waits for the server's events to finish, which it does as it goes: a socket's handler can hold it a moment
    /// longer, as when a probe has just closed.
    @MainActor
    func trackServerForMemoryLeaks(_ sut: ProbeServer, file: StaticString = #filePath, line: UInt = #line) {
        let events = sut.events
        addTeardownBlock { @MainActor [weak sut] in
            _ = await allElements(of: events, file: file, line: line)
            XCTAssertNil(sut, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
        }
    }
}

/// A connected client socket, or `nil` when nothing accepts at `path`.
func connectClient(to path: String) -> Int32? {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    // Set before connecting: once a server has closed the connection, the option can no longer be set.
    var on: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    let connected = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    guard connected == 0 else {
        close(fd)
        return nil
    }
    return fd
}

/// A socket file at `path` that nothing listens on, as a Brim that crashed leaves.
func leaveSocket(at path: String) throws {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(path.utf8)) }
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    defer { close(fd) }
    let bound = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    guard bound == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}

/// Whether a client can connect at `path`; the connection is closed again at once.
func acceptsConnections(at path: String) -> Bool {
    guard let fd = connectClient(to: path) else { return false }
    close(fd)
    return true
}

/// The file's permission bits.
func permissions(of path: String) throws -> Int {
    try (FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int) ?? -1
}

/// Fails unless the server's health is `expected`, or becomes it within five seconds. Each health update is the server
/// saying its health changed, so it is checked again only then.
func assertHealth(_ sut: ProbeServer, _ expected: SourceHealth, file: StaticString = #filePath, line: UInt = #line) async {
    guard await sut.health != expected else { return }
    let reached = XCTestExpectation(description: "health \(expected)")
    let watcher = Task {
        for await _ in sut.healthUpdates where await sut.health == expected {
            reached.fulfill()
            return
        }
    }
    if await XCTWaiter().fulfillment(of: [reached], timeout: 5) != .completed {
        watcher.cancel()
        let health = await sut.health
        XCTAssertEqual(health, expected, file: file, line: line)
    }
}

/// A probe's end of a connection, which never raises `SIGPIPE`.
final class ProbeClient {
    private(set) var fd: Int32?

    init?(path: String) {
        guard let fd = connectClient(to: path) else { return nil }
        self.fd = fd
    }

    deinit { close() }

    func send(_ events: [Event]) throws {
        try send(EventEncoder.encode(events))
    }

    func send(_ text: String) {
        send(Data(text.utf8))
    }

    /// Stops at the first failure, as when the server has closed the connection.
    func send(_ data: Data) {
        guard let fd else { return }
        data.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let written = write(fd, buffer.baseAddress! + offset, buffer.count - offset)
                guard written > 0 else { return }
                offset += written
            }
        }
    }

    /// Whether the server closed its end within `timeout`.
    func isClosedByServer(timeout: Duration = .seconds(1)) -> Bool {
        guard let fd else { return false }
        var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let milliseconds = Int32(timeout.components.seconds * 1000 + timeout.components.attoseconds / 1_000_000_000_000_000)
        guard poll(&descriptor, 1, milliseconds) == 1 else { return false }
        var byte: UInt8 = 0
        return read(fd, &byte, 1) <= 0
    }

    func close() {
        guard let fd else { return }
        Foundation.close(fd)
        self.fd = nil
    }
}

/// Fails unless an event sent on a new connection is the next the server yields. The server reads its connections in turn,
/// so whatever it yielded for a probe it has visibly handled, by closing it or by an event or health, is in by then.
@MainActor
func assertNothingMoreYielded(by sut: ProbeServer, at path: String, file: StaticString = #filePath, line: UInt = #line) async throws {
    let marker = makeEvent(makeSessionStarted("marker"), origin: Event.Origin(pid: 9999))
    try connectProbe(to: path, file: file, line: line).send([marker])
    let received = await collect(1, from: sut.events)
    XCTAssertEqual(received, [marker], file: file, line: line)
}

/// A client connected to the server at `path`.
@MainActor
func connectProbe(to path: String, file: StaticString = #filePath, line: UInt = #line) throws -> ProbeClient {
    try XCTUnwrap(ProbeClient(path: path), "Expected the server to accept", file: file, line: line)
}

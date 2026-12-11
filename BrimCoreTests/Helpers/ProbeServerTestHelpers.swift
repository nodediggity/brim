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
    func makeProbeServer(file: StaticString = #filePath, line: UInt = #line) throws -> (sut: ProbeServer, path: String) {
        let path = try makeSocketDirectory().appending(path: "Brim/probe.sock").path
        let sut = ProbeServer(path: path)
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, path)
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
    let connected = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    guard connected == 0 else {
        close(fd)
        return nil
    }
    return fd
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

func assertHealth(_ sut: ProbeServer, _ expected: SourceHealth, file: StaticString = #filePath, line: UInt = #line) async {
    _ = await eventually { await sut.health == expected }
    let health = await sut.health
    XCTAssertEqual(health, expected, file: file, line: line)
}

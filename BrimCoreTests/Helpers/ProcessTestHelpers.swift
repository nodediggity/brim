import Synchronization
import XCTest

/// An executable shell script named `name` in `directory` that runs `body`.
func makeExecutableScript(named name: String, body: String, in directory: URL) throws -> URL {
    let url = directory.appendingPathComponent(name)
    try Data("#!/bin/sh\n\(body)\n".utf8).write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url
}

/// A shell command that prints `open` while its standard input is open, else `closed`. Nothing is ever written to
/// that input, so it is only ready to read at end of file.
let printStandardInputState = #"perl -MIO::Select -e 'print IO::Select->new(\*STDIN)->can_read(0) ? "closed\n" : "open\n"'"#

/// The first line of `stream`, read as a pid. The stream's consumer stops once it has it.
func firstLinePid(of stream: AsyncThrowingStream<String, any Error>, file: StaticString = #filePath, line: UInt = #line) async throws -> pid_t {
    var iterator = stream.makeAsyncIterator()
    return try await nextLinePid(&iterator, file: file, line: line)
}

func nextLinePid(
    _ iterator: inout AsyncThrowingStream<String, any Error>.Iterator, file: StaticString = #filePath, line: UInt = #line
) async throws -> pid_t {
    let text = try await iterator.next()
    return try XCTUnwrap(text.flatMap { pid_t($0) }, "Expected a pid, got \(String(describing: text))", file: file, line: line)
}

/// Every line, until the stream finishes or throws.
func collectLines(_ stream: AsyncThrowingStream<String, any Error>) async throws -> [String] {
    var lines: [String] = []
    for try await line in stream {
        lines.append(line)
    }
    return lines
}

/// Fails unless the process ends within ten seconds. The system reports its exit, so nothing is polled.
func assertEnds(_ pid: pid_t, file: StaticString = #filePath, line: UInt = #line) async {
    let ended = XCTestExpectation(description: "process \(pid) ended")
    ended.assertForOverFulfill = false
    let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .global())
    source.setEventHandler { ended.fulfill() }
    source.activate()
    // A process gone before the source was made reports nothing to it.
    if kill(pid, 0) != 0 { ended.fulfill() }
    let result = await XCTWaiter().fulfillment(of: [ended], timeout: 10)
    source.cancel()
    XCTAssertTrue(result == .completed || kill(pid, 0) != 0, "process \(pid) still running", file: file, line: line)
}

/// A named pipe, for a test and a child process to wait on each other: opening either end waits until the other end
/// is opened too.
struct NamedPipe {
    let path: String

    init(named name: String = "pipe", in directory: URL) throws {
        path = directory.appendingPathComponent(name).path
        guard mkfifo(path, 0o600) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    /// What a writer sends until it closes its end. Fails, giving what arrived, when no writer comes within ten seconds.
    func read(file: StaticString = #filePath, line: UInt = #line) async -> String {
        let path = path
        let data = await blocking(
            "a writer to open \(path)", file: file, line: line,
            unblock: { Darwin.close(Darwin.open(path, O_WRONLY | O_NONBLOCK)) },
            { FileHandle(forReadingAtPath: path)?.readDataToEndOfFile() ?? Data() })
        return String(decoding: data ?? Data(), as: UTF8.self)
    }

    /// The pid a child wrote.
    func readPid(file: StaticString = #filePath, line: UInt = #line) async throws -> pid_t {
        let text = await read(file: file, line: line).trimmingCharacters(in: .whitespacesAndNewlines)
        return try XCTUnwrap(pid_t(text), "Expected a pid, got \(text)", file: file, line: line)
    }

    /// Opens the writing end and closes it again, so a child waiting to open the reading end goes on.
    func open(file: StaticString = #filePath, line: UInt = #line) async {
        let path = path
        _ = await blocking(
            "a reader to open \(path)", file: file, line: line,
            unblock: { Darwin.close(Darwin.open(path, O_RDONLY | O_NONBLOCK)) },
            { Darwin.close(Darwin.open(path, O_WRONLY)) })
    }

    /// Runs `work`, which may block, on a thread of its own. When it hasn't returned within ten seconds, fails and
    /// calls `unblock` to let it return.
    private func blocking<T: Sendable>(
        _ description: String, file: StaticString, line: UInt, unblock: @escaping @Sendable () -> Void,
        _ work: @escaping @Sendable () -> T
    ) async -> T? {
        let done = XCTestExpectation(description: description)
        let result = Box<T>()
        Thread.detachNewThread {
            result.set(work())
            done.fulfill()
        }
        if await XCTWaiter().fulfillment(of: [done], timeout: 10) != .completed {
            XCTFail("Expected \(description) within ten seconds", file: file, line: line)
            unblock()
        }
        return result.value
    }

    private final class Box<T: Sendable>: Sendable {
        private let stored = Mutex<T?>(nil)
        var value: T? { stored.withLock { $0 } }
        func set(_ value: T) { stored.withLock { $0 = value } }
    }
}

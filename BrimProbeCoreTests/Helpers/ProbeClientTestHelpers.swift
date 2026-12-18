import BrimProbeCore
import Foundation
import XCTest

extension XCTestCase {
    /// A client connecting to `brim` and retrying when `retries` fires, whose reports carry their drops, tracked for leaks and
    /// closed when the test ends.
    @MainActor
    func makeClient(
        capacity: Int = ProbeClient.defaultCapacity, backoff: @escaping ProbeClient.Backoff = { _ in .seconds(1) },
        statusReport: @escaping ProbeClient.StatusReport = { makeReport(dropped: $0) }, stateHandler: ProbeClient.StateHandler? = nil,
        file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: ProbeClient, brim: BrimSpy, retries: RetrySpy) {
        let queue = DispatchQueue(label: "ProbeClientTests")
        let brim = BrimSpy(queue: queue)
        let retries = RetrySpy(queue: queue)
        let sut = ProbeClient(
            path: "/tmp/probe.sock", capacity: capacity, backoff: backoff, statusReport: statusReport, stateHandler: stateHandler, queue: queue,
            connect: { brim.connect(to: $0, on: $1) }, scheduleRetry: { retries.schedule(after: $0, on: $1, $2) })
        track(sut, retries: retries, file: file, line: line)
        return (sut, brim, retries)
    }

    /// A client on a real socket at `path`, retrying when `retries` fires, tracked for leaks and closed when the test ends.
    @MainActor
    func makeSocketClient(
        path: String, capacity: Int = ProbeClient.defaultCapacity, stateHandler: ProbeClient.StateHandler? = nil, file: StaticString = #filePath,
        line: UInt = #line
    ) -> (sut: ProbeClient, retries: RetrySpy) {
        let queue = DispatchQueue(label: "ProbeClientSocketTests")
        let retries = RetrySpy(queue: queue)
        let sut = ProbeClient(
            path: path, capacity: capacity, statusReport: { makeReport(dropped: $0) }, stateHandler: stateHandler, queue: queue,
            scheduleRetry: { retries.schedule(after: $0, on: $1, $2) })
        track(sut, retries: retries, file: file, line: line)
        return (sut, retries)
    }

    /// A pending retry holds the client, as a timer holds its work, so the retries left fire once the client is closed.
    @MainActor
    private func track(_ sut: ProbeClient, retries: RetrySpy, file: StaticString, line: UInt) {
        trackForMemoryLeaks(sut, file: file, line: line)
        addTeardownBlock { [weak sut] in
            sut?.close()
            retries.fire()
        }
    }
}

/// Stands in for Brim's socket, on the client's queue: refuses each connection until it listens, and keeps each it takes.
///
/// Read on the client's queue, so what the test reads comes after everything the client was given before.
final class BrimSpy: @unchecked Sendable {
    private let queue: DispatchQueue
    private var isListening = false
    private var room: Int?
    private var taken: [ConnectionSpy] = []
    private var attempts = 0

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    var connections: [ConnectionSpy] { queue.sync { taken } }
    var connectAttempts: Int { queue.sync { attempts } }

    /// Takes the connections from now on, each with room for `room` bytes until Brim reads, or for any number.
    func listen(room: Int? = nil) {
        queue.sync {
            isListening = true
            self.room = room
        }
    }

    func stopListening() {
        queue.sync { isListening = false }
    }

    func connect(to path: String, on queue: DispatchQueue) -> Result<any ProbeConnection, ProbeConnectionFailure> {
        attempts += 1
        guard isListening else { return .failure(ProbeConnectionFailure("connect", code: ENOENT)) }
        let connection = ConnectionSpy(queue: queue, room: room)
        taken.append(connection)
        return .success(connection)
    }
}

/// One connection as Brim sees it, on the client's queue: takes bytes while it has room, and fails each write once Brim
/// closes it.
final class ConnectionSpy: ProbeConnection, @unchecked Sendable {
    private let queue: DispatchQueue
    private var room: Int?
    private var bytes = Data()
    private var isClosedByBrim = false
    private var isClosedByClient = false
    private var waiting: (() -> Void)?

    init(queue: DispatchQueue, room: Int?) {
        self.queue = queue
        self.room = room
    }

    var received: Data { queue.sync { bytes } }
    /// The whole lines received, each with its newline.
    var lines: [Data] {
        var lines: [Data] = []
        var rest = received[...]
        while let newline = rest.firstIndex(of: UInt8(ascii: "\n")) {
            lines.append(Data(rest[...newline]))
            rest = rest[(newline + 1)...]
        }
        return lines
    }
    var isClosed: Bool { queue.sync { isClosedByClient } }

    /// Brim reads what's come, leaving room for `room` more bytes, or for any number, and wakes a client waiting for room.
    func read(leavingRoomFor room: Int? = nil) {
        queue.sync {
            self.room = room
            wake()
        }
    }

    /// Brim closes its end: each write fails from now on, and a client waiting for room is woken, as a socket wakes it.
    func closeByBrim() {
        queue.sync {
            isClosedByBrim = true
            wake()
        }
    }

    func write(_ bytes: UnsafeRawBufferPointer) -> Result<Int, ProbeConnectionFailure> {
        guard !isClosedByBrim else { return .failure(ProbeConnectionFailure("write", code: EPIPE)) }
        let count = min(bytes.count, room ?? bytes.count)
        guard count > 0 else { return .failure(ProbeConnectionFailure("write", code: EAGAIN)) }
        self.bytes.append(contentsOf: bytes.prefix(count))
        room = room.map { $0 - count }
        return .success(count)
    }

    func whenWritable(_ handler: @escaping () -> Void) {
        waiting = handler
    }

    func close() {
        isClosedByClient = true
        waiting = nil
    }

    private func wake() {
        let handler = waiting
        waiting = nil
        handler?()
    }
}

/// Keeps each retry the client schedules, to run on the client's queue when the test fires it.
final class RetrySpy: @unchecked Sendable {
    private let queue: DispatchQueue
    private var scheduled: [Duration] = []
    private var pending: [@Sendable () -> Void] = []

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    var delays: [Duration] { queue.sync { scheduled } }

    func schedule(after delay: Duration, on queue: DispatchQueue, _ retry: @escaping @Sendable () -> Void) {
        scheduled.append(delay)
        pending.append(retry)
    }

    /// Runs the retries pending, each on the client's queue.
    func fire() {
        let due = queue.sync {
            defer { pending = [] }
            return pending
        }
        for retry in due { queue.sync(execute: retry) }
    }
}

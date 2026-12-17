import BrimCore
import Synchronization
import XCTest

/// Device updates the test sends, to whichever subscription is the latest.
final class DeviceUpdatesStub: Sendable {
    typealias Update = Result<[SimulatorDevice], any Error>
    private let continuations = Mutex<[AsyncStream<Update>.Continuation]>([])

    var subscriptions: Int { continuations.withLock { $0.count } }

    func updates() -> AsyncStream<Update> {
        let (stream, continuation) = AsyncStream<Update>.makeStream()
        continuations.withLock { $0.append(continuation) }
        return stream
    }

    func send(_ devices: [SimulatorDevice]) {
        _ = continuations.withLock { $0.last?.yield(.success(devices)) }
    }

    func fail(_ error: any Error) {
        _ = continuations.withLock { $0.last?.yield(.failure(error)) }
    }
}

/// Each simulator's log as streams the test writes to, numbered in the order the source opened them.
final class LogLinesStub: Sendable {
    struct Opened: Sendable {
        let udid: String
        let predicate: String
        let continuation: AsyncThrowingStream<String, any Error>.Continuation
    }

    private let state = Mutex<(opened: [Opened], ended: Set<Int>)>(([], []))

    var opened: [(udid: String, predicate: String)] {
        state.withLock { $0.opened.map { ($0.udid, $0.predicate) } }
    }

    /// The streams that finished or that the source stopped consuming.
    var ended: Set<Int> { state.withLock { $0.ended } }

    func lines(udid: String, predicate: String) -> AsyncThrowingStream<String, any Error> {
        let (stream, continuation) = AsyncThrowingStream<String, any Error>.makeStream()
        let index = state.withLock { state in
            state.opened.append(Opened(udid: udid, predicate: predicate, continuation: continuation))
            return state.opened.count - 1
        }
        continuation.onTermination = { [weak self] _ in
            _ = self?.state.withLock { $0.ended.insert(index) }
        }
        return stream
    }

    /// Does nothing for a stream that wasn't opened, so a test fails on its assertions rather than crashing.
    func send(_ line: String, toStream index: Int) {
        _ = continuation(index)?.yield(line)
    }

    func finish(stream index: Int, throwing error: (any Error)? = nil) {
        continuation(index)?.finish(throwing: error)
    }

    private func continuation(_ index: Int) -> AsyncThrowingStream<String, any Error>.Continuation? {
        state.withLock { $0.opened.indices.contains(index) ? $0.opened[index].continuation : nil }
    }
}

/// Records each backoff; the first `returningAtOnce` return at once, later ones wait until cancelled.
final class BackoffRecorder: Sendable {
    private let delays = Mutex<[Duration]>([])
    private let returningAtOnce: Int

    init(returningAtOnce: Int) {
        self.returningAtOnce = returningAtOnce
    }

    var recorded: [Duration] { delays.withLock { $0 } }

    func wait(_ delay: Duration) async throws {
        let count = delays.withLock { delays in
            delays.append(delay)
            return delays.count
        }
        if count > returningAtOnce {
            try await Task.sleep(for: .seconds(60))
        }
    }
}

/// A clock the test moves on.
final class ClockStub: Sendable {
    private let instant = Mutex(ContinuousClock.now)

    var now: ContinuousClock.Instant { instant.withLock { $0 } }

    func advance(by duration: Duration) {
        instant.withLock { $0 += duration }
    }
}

extension XCTestCase {
    /// A log source on test doubles, tracked for leaks. Its first `backoffsReturningAtOnce` backoffs return at once,
    /// later ones wait until cancelled.
    @MainActor
    func makeLogStreamSource(
        predicate: String? = nil, backoffsReturningAtOnce: Int = 0, file: StaticString = #filePath, line: UInt = #line
    ) -> (source: LogStreamSource, updates: DeviceUpdatesStub, lines: LogLinesStub, backoff: BackoffRecorder, clock: ClockStub) {
        let updates = DeviceUpdatesStub()
        let lines = LogLinesStub()
        let backoff = BackoffRecorder(returningAtOnce: backoffsReturningAtOnce)
        let clock = ClockStub()
        let source = LogStreamSource(
            deviceUpdates: updates.updates, lines: lines.lines, bundleIdentifier: { _ in nil },
            predicateOverride: predicate, wait: backoff.wait, now: { clock.now })
        trackForMemoryLeaks(source, file: file, line: line)
        return (source, updates, lines, backoff, clock)
    }
}

/// Starts the source, boots the simulators and waits until each one's stream is open.
@MainActor
func startStreaming(
    _ source: LogStreamSource, _ updates: DeviceUpdatesStub, _ lines: LogLinesStub, udids: [String], file: StaticString = #filePath,
    line: UInt = #line
) async {
    await source.start()
    updates.send(udids.map { makeDevice(udid: $0, state: "Booted") })
    await assertEventually({ lines.opened.count == udids.count }, file: file, line: line)
}

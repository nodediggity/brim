import BrimCore
import Synchronization
import XCTest

/// Device updates the test sends, to whichever subscription is the latest. A subscription asks for each update when
/// it is ready for it, so it has taken in the last one in full by the time it asks again.
final class DeviceUpdatesStub: Sendable {
    typealias Update = Result<[SimulatorDevice], any Error>

    private struct Subscription {
        var pending: [Update] = []
        var waiting: CheckedContinuation<Update?, Never>?
        var requests = 0
        var cancelled = false
    }

    private let record = SpyRecord<[Subscription]>([])

    var subscriptions: Int { record.value.count }

    func updates() -> AsyncStream<Update> {
        let index = record.update { subscriptions in
            subscriptions.append(Subscription())
            return subscriptions.count - 1
        }
        return AsyncStream(unfolding: { [self] in await next(for: index) }, onCancel: { [self] in cancel(index) })
    }

    func send(_ devices: [SimulatorDevice]) {
        deliver(.success(devices))
    }

    func fail(_ error: any Error) {
        deliver(.failure(error))
    }

    /// Waits until the latest subscription has asked for an update after taking `count` of them.
    func waitUntilTaken(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.last.map { $0.requests > count } ?? false }, "\(count) updates taken", file: file, line: line)
    }

    /// Waits until the latest subscription has ended.
    func waitUntilCancelled(file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.last?.cancelled ?? false }, "the subscription to end", file: file, line: line)
    }

    private func next(for index: Int) async -> Update? {
        await withCheckedContinuation { continuation in
            let ready: Update?? = record.update { subscriptions in
                subscriptions[index].requests += 1
                if subscriptions[index].cancelled { return .some(nil) }
                guard subscriptions[index].pending.isEmpty else { return .some(subscriptions[index].pending.removeFirst()) }
                subscriptions[index].waiting = continuation
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
    }

    private func cancel(_ index: Int) {
        let waiting = record.update { subscriptions in
            subscriptions[index].cancelled = true
            defer { subscriptions[index].waiting = nil }
            return subscriptions[index].waiting
        }
        waiting?.resume(returning: nil)
    }

    private func deliver(_ update: Update) {
        let waiting = record.update { subscriptions -> CheckedContinuation<Update?, Never>? in
            guard let index = subscriptions.indices.last, !subscriptions[index].cancelled else { return nil }
            guard let waiting = subscriptions[index].waiting else {
                subscriptions[index].pending.append(update)
                return nil
            }
            subscriptions[index].waiting = nil
            return waiting
        }
        waiting?.resume(returning: update)
    }
}

/// Each simulator's log as streams the test writes to, numbered in the order the source opened them.
final class LogLinesStub: Sendable {
    private struct Opened {
        let udid: String
        let predicate: String
        let continuation: AsyncThrowingStream<String, any Error>.Continuation
    }

    private let record = SpyRecord<(opened: [Opened], ended: Set<Int>)>(([], []))

    var opened: [(udid: String, predicate: String)] {
        record.value.opened.map { ($0.udid, $0.predicate) }
    }

    /// The streams that finished or that the source stopped consuming.
    var ended: Set<Int> { record.value.ended }

    func lines(udid: String, predicate: String) -> AsyncThrowingStream<String, any Error> {
        let (stream, continuation) = AsyncThrowingStream<String, any Error>.makeStream()
        let index = record.update { state in
            state.opened.append(Opened(udid: udid, predicate: predicate, continuation: continuation))
            return state.opened.count - 1
        }
        continuation.onTermination = { [weak self] _ in
            self?.record.update { _ = $0.ended.insert(index) }
        }
        return stream
    }

    func waitUntilOpened(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.opened.count >= count }, "\(count) streams opened", file: file, line: line)
    }

    func waitUntilEnded(_ streams: Set<Int>, file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { streams.isSubset(of: $0.ended) }, "streams \(streams) ended", file: file, line: line)
    }

    /// Whether the stream took the line: a stream that wasn't opened, or that ended, drops it.
    @discardableResult
    func send(_ line: String, toStream index: Int) -> Bool {
        guard case .enqueued = continuation(index)?.yield(line) else { return false }
        return true
    }

    func finish(stream index: Int, throwing error: (any Error)? = nil) {
        continuation(index)?.finish(throwing: error)
    }

    private func continuation(_ index: Int) -> AsyncThrowingStream<String, any Error>.Continuation? {
        let opened = record.value.opened
        return opened.indices.contains(index) ? opened[index].continuation : nil
    }
}

/// Records each backoff. The first `returningAtOnce` return at once, later ones wait until cancelled.
final class BackoffSpy: Sendable {
    private struct State {
        var delays: [Duration] = []
        var cancelled = 0
        var waiting: [Int: CheckedContinuation<Void, Never>] = [:]
        var cancelledBeforeWaiting: Set<Int> = []
    }

    private let record = SpyRecord(State())
    private let returningAtOnce: Int

    init(returningAtOnce: Int) {
        self.returningAtOnce = returningAtOnce
    }

    var recorded: [Duration] { record.value.delays }
    var cancelled: Int { record.value.cancelled }

    func waitUntilRecorded(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.delays.count >= count }, "\(count) backoffs", file: file, line: line)
    }

    func waitUntilCancelled(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.cancelled >= count }, "\(count) backoffs cancelled", file: file, line: line)
    }

    func wait(_ delay: Duration) async throws {
        let index = record.update { state in
            state.delays.append(delay)
            return state.delays.count - 1
        }
        guard index >= returningAtOnce else { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let cancelled = record.update { state in
                    if state.cancelledBeforeWaiting.contains(index) { return true }
                    state.waiting[index] = continuation
                    return false
                }
                if cancelled { continuation.resume() }
            }
        } onCancel: {
            let waiting = record.update { state in
                guard let waiting = state.waiting.removeValue(forKey: index) else {
                    state.cancelledBeforeWaiting.insert(index)
                    return nil as CheckedContinuation<Void, Never>?
                }
                return waiting
            }
            waiting?.resume()
        }
        record.update { $0.cancelled += 1 }
        throw CancellationError()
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
    ) -> (source: LogStreamSource, updates: DeviceUpdatesStub, lines: LogLinesStub, backoff: BackoffSpy, clock: ClockStub) {
        let updates = DeviceUpdatesStub()
        let lines = LogLinesStub()
        let backoff = BackoffSpy(returningAtOnce: backoffsReturningAtOnce)
        let clock = ClockStub()
        let source = LogStreamSource(
            deviceUpdates: updates.updates, lines: lines.lines, bundleIdentifier: { _ in nil },
            predicateOverride: predicate, wait: backoff.wait, now: { clock.now })
        trackForMemoryLeaks(source, file: file, line: line)
        return (source, updates, lines, backoff, clock)
    }
}

/// Starts the source and boots the simulators, waiting until it has taken that list in.
@MainActor
func startStreaming(
    _ source: LogStreamSource, _ updates: DeviceUpdatesStub, udids: [String], file: StaticString = #filePath, line: UInt = #line
) async {
    await source.start()
    updates.send(udids.map { makeDevice(udid: $0, state: "Booted") })
    await updates.waitUntilTaken(1, file: file, line: line)
}

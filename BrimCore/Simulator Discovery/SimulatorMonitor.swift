import Foundation
import Synchronization

/// Polls for simulators, emitting the list when it changes. Every subscriber shares one poll.
public final class SimulatorMonitor: Sendable {
    public typealias List = @Sendable () async throws -> [SimulatorDevice]
    public typealias Wait = @Sendable () async throws -> Void
    public typealias Update = Result<[SimulatorDevice], any Error>

    private let list: List
    private let wait: Wait
    private let subscribers = Subscribers()

    /// `wait` runs after each poll; the default waits 2 seconds.
    public init(list: @escaping List, wait: @escaping Wait = { try await Task.sleep(for: .seconds(2)) }) {
        self.list = list
        self.wait = wait
    }

    /// The latest result at once, then a result whenever the devices or their states change, or after a failure.
    /// A run of failed polls emits one failure. With `bootedOnly`, devices that aren't booted are left out first,
    /// so only boots and shutdowns cause an emission. Polling starts with the first subscriber and stops when the
    /// last one does.
    public func updates(bootedOnly: Bool = true) -> AsyncStream<Update> {
        let (stream, continuation) = AsyncStream<Update>.makeStream()
        let id = subscribers.add(Subscriber(bootedOnly: bootedOnly, continuation: continuation), poll: { [list, wait, subscribers] run in
            Task { await Self.poll(list: list, wait: wait, run: run, publishingTo: subscribers) }
        })
        continuation.onTermination = { [subscribers] _ in subscribers.remove(id) }
        return stream
    }

    /// `run` numbers this poll among those started, so a stopped one that finishes late reaches no newer subscriber.
    private static func poll(list: List, wait: Wait, run: Int, publishingTo subscribers: Subscribers) async {
        var lastFailed = false
        while !Task.isCancelled {
            do {
                subscribers.publish(.success(try await list()), from: run)
                lastFailed = false
            } catch {
                guard !Task.isCancelled else { break }
                if !lastFailed {
                    subscribers.publish(.failure(error), from: run)
                }
                lastFailed = true
            }
            do {
                try await wait()
            } catch {
                break
            }
        }
        subscribers.finishAll(from: run)
    }

    /// A subscriber's filter, and the last devices it was given so it hears only of changes.
    private struct Subscriber {
        let bootedOnly: Bool
        let continuation: AsyncStream<Update>.Continuation
        var lastKey: Set<String>?

        mutating func send(_ update: Update) {
            switch update {
            case let .success(listed):
                let devices = bootedOnly ? listed.filter(\.isBooted) : listed
                let key = Set(devices.map { "\($0.udid)|\($0.state)" })
                guard key != lastKey else { return }
                lastKey = key
                continuation.yield(.success(devices))
            case .failure:
                lastKey = nil
                continuation.yield(update)
            }
        }
    }

    /// The subscribers, the latest result for new ones, and the poll that runs while there is any subscriber.
    private final class Subscribers: Sendable {
        private struct State {
            var subscribers: [UUID: Subscriber] = [:]
            var latest: Update?
            var polling: Task<Void, Never>?
            var run = 0
        }

        private let state = Mutex(State())

        func add(_ subscriber: Subscriber, poll: (Int) -> Task<Void, Never>) -> UUID {
            let id = UUID()
            state.withLock { state in
                var subscriber = subscriber
                if let latest = state.latest { subscriber.send(latest) }
                state.subscribers[id] = subscriber
                if state.polling == nil {
                    state.run += 1
                    state.polling = poll(state.run)
                }
            }
            return id
        }

        func remove(_ id: UUID) {
            state.withLock { state in
                state.subscribers[id] = nil
                guard state.subscribers.isEmpty else { return }
                state.polling?.cancel()
                state.polling = nil
                state.latest = nil
            }
        }

        func publish(_ update: Update, from run: Int) {
            state.withLock { state in
                guard run == state.run, state.polling != nil else { return }
                state.latest = update
                for id in state.subscribers.keys {
                    state.subscribers[id]?.send(update)
                }
            }
        }

        /// Finishing a stream calls its termination handler, which takes the lock, so it is done outside it.
        func finishAll(from run: Int) {
            let finished = state.withLock { state -> [AsyncStream<Update>.Continuation] in
                guard run == state.run, state.polling != nil else { return [] }
                defer { state = State(run: state.run) }
                return state.subscribers.values.map(\.continuation)
            }
            finished.forEach { $0.finish() }
        }
    }

    /// Lists simulators from the device set, or with `simctl list devices -j` when the device set can't be listed.
    /// Listing with `simctl` costs too much CPU to do every few seconds unless it has to.
    /// - Parameter output: Runs the executable with the arguments and gives its standard output.
    public static func automatic(
        deviceSet: URL = CoreSimulator.deviceSet, simctl: String = CoreSimulator.simctl,
        output: @escaping @Sendable (_ executable: String, _ arguments: [String]) async throws -> Data
    ) -> List {
        let reader = DeviceSetReader(directory: deviceSet)
        return {
            do {
                return try reader.devices()
            } catch {
                return try SimctlDeviceList.decode(try await output(simctl, ["list", "devices", "-j"]))
            }
        }
    }
}

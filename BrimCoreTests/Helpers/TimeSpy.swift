import Foundation
import Synchronization

/// A clock for tests: `advance` moves `now` on; `sleep` records the duration asked for and moves `now` on by it, plus `oversleep`.
final class TimeSpy: Sendable {
    private struct State {
        var now: Date
        var sleeps: [Duration] = []

        mutating func advance(by duration: Duration) {
            now += TimeInterval(duration / .seconds(1))
        }
    }

    private let state: Mutex<State>
    private let oversleep: Duration

    init(now: Date = Date(timeIntervalSince1970: 1_800_000_000), oversleep: Duration = .zero) {
        state = Mutex(State(now: now))
        self.oversleep = oversleep
    }

    /// The sleeps in milliseconds, to the microsecond, so `Date`'s rounding doesn't show.
    var sleeps: [Double] { state.withLock { $0.sleeps.map { ($0 / .microseconds(1)).rounded() / 1000 } } }

    func now() -> Date { state.withLock { $0.now } }

    func sleep(for duration: Duration) {
        state.withLock {
            $0.sleeps.append(duration)
            $0.advance(by: duration + oversleep)
        }
    }

    func advance(by duration: Duration) {
        state.withLock { $0.advance(by: duration) }
    }
}

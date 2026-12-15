import BrimProbeCore
import Synchronization

/// Keeps the lines the probe logs.
final class LogSpy: ProbeLog {
    enum Level {
        case notice, debug, error
    }

    private let state = Mutex<[(line: String, queue: String, level: Level)]>([])

    var lines: [String] { state.withLock { $0.map(\.line) } }
    /// The label of the queue each line was logged from.
    var queues: [String] { state.withLock { $0.map(\.queue) } }
    var errors: [String] { lines(at: .error) }
    var debugLines: [String] { lines(at: .debug) }

    func lines(containing text: String) -> [String] {
        lines.filter { $0.contains(text) }
    }

    func notice(_ line: String) {
        record(line, at: .notice)
    }

    func debug(_ line: String) {
        record(line, at: .debug)
    }

    func error(_ line: String) {
        record(line, at: .error)
    }

    private func lines(at level: Level) -> [String] {
        state.withLock { $0.filter { $0.level == level }.map(\.line) }
    }

    private func record(_ line: String, at level: Level) {
        let queue = currentQueueLabel()
        state.withLock { $0.append((line, queue, level)) }
    }
}

import BrimProbeCore
import Synchronization

/// Keeps the lines the probe logs.
final class LogSpy: ProbeLog {
    private let state = Mutex<[(line: String, queue: String, isError: Bool)]>([])

    var lines: [String] { state.withLock { $0.map(\.line) } }
    /// The label of the queue each line was logged from.
    var queues: [String] { state.withLock { $0.map(\.queue) } }
    var errors: [String] { state.withLock { $0.filter(\.isError).map(\.line) } }

    func lines(containing text: String) -> [String] {
        lines.filter { $0.contains(text) }
    }

    func notice(_ line: String) {
        let queue = currentQueueLabel()
        state.withLock { $0.append((line, queue, false)) }
    }

    func debug(_ line: String) {
        let queue = currentQueueLabel()
        state.withLock { $0.append((line, queue, false)) }
    }

    func error(_ line: String) {
        let queue = currentQueueLabel()
        state.withLock { $0.append((line, queue, true)) }
    }
}

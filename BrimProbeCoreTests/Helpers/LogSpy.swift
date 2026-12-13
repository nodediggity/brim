import BrimProbeCore
import Dispatch
import Synchronization

/// Keeps the lines the probe logs.
final class LogSpy: ProbeLog {
    private let state = Mutex<[(line: String, queue: String)]>([])

    var lines: [String] { state.withLock { $0.map(\.line) } }
    /// The label of the queue each line was logged from.
    var queues: [String] { state.withLock { $0.map(\.queue) } }

    func lines(containing text: String) -> [String] {
        lines.filter { $0.contains(text) }
    }

    func notice(_ line: String) {
        let queue = String(cString: __dispatch_queue_get_label(nil))
        state.withLock { $0.append((line, queue)) }
    }
}

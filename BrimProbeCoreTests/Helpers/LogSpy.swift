import BrimProbeCore
import Synchronization

/// Keeps the lines the probe logs.
final class LogSpy: ProbeLog {
    private let state = Mutex<[String]>([])

    var lines: [String] { state.withLock { $0 } }

    func lines(containing text: String) -> [String] {
        state.withLock { $0.filter { $0.contains(text) } }
    }

    func notice(_ line: String) {
        state.withLock { $0.append(line) }
    }
}

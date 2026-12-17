import Foundation
import Synchronization

/// The children a runner started that haven't exited yet, so all can be ended when Brim quits.
final class ProcessRegistry: Sendable {
    private let running = Mutex<[ObjectIdentifier: RunningProcess]>([:])

    var count: Int {
        running.withLock { $0.count }
    }

    func add(_ process: RunningProcess) {
        running.withLock { $0[ObjectIdentifier(process)] = process }
    }

    func remove(_ process: RunningProcess) {
        _ = running.withLock { $0.removeValue(forKey: ObjectIdentifier(process)) }
    }

    /// Blocks until every child has exited or the grace period has passed, then kills those still running.
    func terminateAll(gracePeriod: Duration) {
        let processes = running.withLock { Array($0.values) }
        for process in processes { process.sendTerminate() }
        let (seconds, attoseconds) = gracePeriod.components
        let deadline = DispatchTime.now() + Double(seconds) + Double(attoseconds) * 1e-18
        for process in processes where !process.waitForExit(until: deadline) {
            process.kill()
        }
    }
}

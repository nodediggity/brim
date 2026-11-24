import Synchronization

/// The children a runner started that haven't exited yet, so all can be sent SIGTERM when Brim quits.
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

    func terminateAll() {
        let processes = running.withLock { Array($0.values) }
        for process in processes {
            process.terminate()
        }
    }
}

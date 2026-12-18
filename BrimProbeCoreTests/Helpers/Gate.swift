import Synchronization

/// Holds each task that waits on it until the test opens it.
final class Gate: Sendable {
    private let state = Mutex<(isOpen: Bool, waiting: [CheckedContinuation<Void, Never>])>((false, []))

    func wait() async {
        await withCheckedContinuation { continuation in
            let isOpen = state.withLock {
                if !$0.isOpen { $0.waiting.append(continuation) }
                return $0.isOpen
            }
            if isOpen { continuation.resume() }
        }
    }

    func open() {
        let waiting = state.withLock {
            $0.isOpen = true
            defer { $0.waiting = [] }
            return $0.waiting
        }
        for continuation in waiting { continuation.resume() }
    }
}

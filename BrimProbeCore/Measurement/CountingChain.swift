import Synchronization

/// Runs the probe's token counts one at a time, in the order they're asked for, as each takes seconds on the model the app's
/// requests are using.
public final class CountingChain: Sendable {
    private let last = Mutex<Task<Void, Never>?>(nil)

    public init() {}

    public func run(_ count: @escaping @Sendable () async -> Void) {
        last.withLock { last in
            let previous = last
            last = Task.detached(priority: .utility) {
                await previous?.value
                await count()
            }
        }
    }
}

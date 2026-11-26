/// The simulators as last listed.
@MainActor
public final class SimulatorList {
    public private(set) var devices: [SimulatorDevice] = []

    private let changed: @MainActor () -> Void
    private var watch: Task<Void, Never>?

    public init(changed: @escaping @MainActor () -> Void) {
        self.changed = changed
    }

    isolated deinit {
        watch?.cancel()
    }

    /// Keeps the list each update gives; a failed poll leaves the last one. Replaces any updates watched before.
    public func watch(_ updates: AsyncStream<SimulatorMonitor.Update>) {
        watch?.cancel()
        watch = Task { [weak self] in
            for await update in updates {
                guard !Task.isCancelled else { return }
                if case let .success(devices) = update {
                    self?.devices = devices
                    self?.changed()
                }
            }
        }
    }
}

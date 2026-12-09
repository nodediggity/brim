/// The booted simulators as last listed; a failed poll keeps the last list.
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

    public func watch(_ updates: AsyncStream<[SimulatorDevice]>) {
        watch?.cancel()
        watch = Task { [weak self] in
            for await devices in updates {
                guard !Task.isCancelled else { return }
                self?.devices = devices
                self?.changed()
            }
        }
    }
}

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

    /// Reads `updates` in place of any read before, until they finish, the list goes or it watches others. The task
    /// reading them is returned, so a caller can wait until it has.
    @discardableResult
    public func watch(_ updates: AsyncStream<[SimulatorDevice]>) -> Task<Void, Never> {
        watch?.cancel()
        let watch = Task { [weak self] in
            for await devices in updates {
                guard !Task.isCancelled else { return }
                self?.devices = devices
                self?.changed()
            }
        }
        self.watch = watch
        return watch
    }
}

import Foundation

/// Polls for simulators, emitting the list when it changes.
public final class SimulatorMonitor: Sendable {
    public typealias List = @Sendable () async throws -> [SimulatorDevice]
    public typealias Wait = @Sendable () async throws -> Void

    private let list: List
    private let wait: Wait

    /// `wait` runs after each poll; the default waits 2 seconds.
    public init(list: @escaping List, wait: @escaping Wait = { try await Task.sleep(for: .seconds(2)) }) {
        self.list = list
        self.wait = wait
    }

    /// The first result at once, then a result whenever the devices or their states change, or after a failure.
    /// A run of failed polls emits one failure. With `bootedOnly`, devices that aren't booted are left out first,
    /// so only boots and shutdowns cause an emission. Polling stops when the consumer does.
    public func updates(bootedOnly: Bool = true) -> AsyncStream<Result<[SimulatorDevice], any Error>> {
        AsyncStream { continuation in
            let task = Task { [list, wait] in
                var lastKey: Set<String>?
                var lastFailed = false
                while !Task.isCancelled {
                    do {
                        let listed = try await list()
                        let devices = bootedOnly ? listed.filter(\.isBooted) : listed
                        let key = Set(devices.map { "\($0.udid)|\($0.state)" })
                        if key != lastKey || lastFailed {
                            continuation.yield(.success(devices))
                            lastKey = key
                        }
                        lastFailed = false
                    } catch {
                        guard !Task.isCancelled else { break }
                        if !lastFailed {
                            continuation.yield(.failure(error))
                        }
                        lastFailed = true
                        lastKey = nil
                    }
                    do {
                        try await wait()
                    } catch {
                        break
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Lists simulators from the device set, or with `simctl list devices -j` when the device set can't be listed.
    /// Listing with `simctl` costs too much CPU to do every few seconds unless it has to.
    public static func automatic(
        deviceSet: URL = CoreSimulator.deviceSet, simctl: String = CoreSimulator.simctl, runner: ProcessRunner,
        timeout: Duration = .seconds(10)
    ) -> List {
        let reader = DeviceSetReader(directory: deviceSet)
        return {
            do {
                return try reader.devices()
            } catch {
                let output = try await runner.output(simctl, ["list", "devices", "-j"], timeout: timeout)
                return try SimctlDeviceList.decode(output)
            }
        }
    }
}

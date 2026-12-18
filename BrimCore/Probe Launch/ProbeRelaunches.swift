/// Each app's relaunch with the probe: running until it ends, then cleared on success, or failed until dismissed.
@MainActor
public final class ProbeRelaunches {
    public enum State {
        case running
        case failed(any Error)
    }

    /// Called on the main actor, so a launch that answers at once has ended by the time `relaunch` returns.
    public typealias Launch = @MainActor @Sendable (_ bundleID: String, _ udid: String, _ captureText: Bool) async throws -> Int32

    private let configuration: ProbeRelaunchConfiguration
    private let simulators: @MainActor () -> [SimulatorDevice]
    private let captureText: @MainActor () -> Bool
    private let changed: @MainActor () -> Void
    private var states: [ProcessID: State] = [:]

    public init(
        _ configuration: ProbeRelaunchConfiguration, simulators: @escaping @MainActor () -> [SimulatorDevice],
        captureText: @escaping @MainActor () -> Bool, changed: @escaping @MainActor () -> Void
    ) {
        self.configuration = configuration
        self.simulators = simulators
        self.captureText = captureText
        self.changed = changed
    }

    public var relaunches: AppRelaunches {
        AppRelaunches(probeServerIsOn: configuration.probeServerIsOn, probeIsBundled: configuration.probeIsBundled, states: states)
    }

    public func unavailability(of process: ProcessID, bundleID: String?) -> RelaunchUnavailable? {
        relaunches.unavailability(of: process, bundleID: bundleID, simulators: simulators())
    }

    /// Starts the relaunch, unless the app is already relaunching or can't be; the task ends with it. It runs at once
    /// until the launch first waits.
    @discardableResult
    public func relaunch(_ process: ProcessID, bundleID: String?) -> Task<Void, Never>? {
        guard !isRunning(process), unavailability(of: process, bundleID: bundleID) == nil,
            let udid = process.udid, let bundleID
        else { return nil }
        states[process] = .running
        changed()
        let launch = configuration.launch
        let captureText = captureText()
        return Task.immediate { [weak self] in
            let result = await Result { try await launch(bundleID, udid, captureText) }
            self?.finish(process, bundleID: bundleID, with: result)
        }
    }

    /// Clears a failed relaunch; one still running is left.
    public func dismiss(_ process: ProcessID) {
        guard case .failed = states[process] else { return }
        states[process] = nil
        changed()
    }

    private func finish(_ process: ProcessID, bundleID: String, with result: Result<Int32, any Error>) {
        switch result {
        case .success(let pid):
            states[process] = nil
            configuration.relaunched(bundleID, pid)
        case .failure(let error):
            states[process] = .failed(error)
        }
        changed()
    }

    private func isRunning(_ process: ProcessID) -> Bool {
        if case .running = states[process] { true } else { false }
    }
}

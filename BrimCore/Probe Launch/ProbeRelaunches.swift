/// Each app's relaunch with the probe: running until it ends, then cleared on success, or failed until dismissed.
@MainActor
public final class ProbeRelaunches {
    public enum State {
        case running
        case failed(any Error)
    }

    public typealias Launch = @Sendable (_ bundleID: String, _ udid: String, _ captureText: Bool) async throws -> Int32

    private let simulators: @MainActor () -> [SimulatorDevice]
    private let probeServerIsOn: Bool
    private let probeIsBundled: Bool
    private let captureText: @MainActor () -> Bool
    private let launch: Launch
    private let relaunched: @MainActor (_ bundleID: String, _ pid: Int32) -> Void
    private let changed: @MainActor () -> Void
    private var states: [ProcessID: State] = [:]

    public init(
        simulators: @escaping @MainActor () -> [SimulatorDevice], probeServerIsOn: Bool, probeIsBundled: Bool,
        captureText: @escaping @MainActor () -> Bool, launch: @escaping Launch,
        relaunched: @escaping @MainActor (_ bundleID: String, _ pid: Int32) -> Void, changed: @escaping @MainActor () -> Void
    ) {
        self.simulators = simulators
        self.probeServerIsOn = probeServerIsOn
        self.probeIsBundled = probeIsBundled
        self.captureText = captureText
        self.launch = launch
        self.relaunched = relaunched
        self.changed = changed
    }

    public var relaunches: AppRelaunches {
        AppRelaunches(probeServerIsOn: probeServerIsOn, probeIsBundled: probeIsBundled, states: states)
    }

    public func state(for process: ProcessID) -> State? {
        states[process]
    }

    public func unavailability(of process: ProcessID, bundleID: String?) -> RelaunchUnavailable? {
        relaunches.unavailability(of: process, bundleID: bundleID, simulators: simulators())
    }

    /// Starts the relaunch, unless the app is already relaunching or can't be; the task ends with it.
    @discardableResult
    public func relaunch(_ process: ProcessID, bundleID: String?) -> Task<Void, Never>? {
        guard !isRunning(process), unavailability(of: process, bundleID: bundleID) == nil,
            let udid = process.udid, let bundleID
        else { return nil }
        states[process] = .running
        changed()
        let launch = launch
        let captureText = captureText()
        return Task { [weak self] in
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
        case let .success(pid):
            states[process] = nil
            relaunched(bundleID, pid)
        case let .failure(error):
            states[process] = .failed(error)
        }
        changed()
    }

    private func isRunning(_ process: ProcessID) -> Bool {
        if case .running = states[process] { true } else { false }
    }
}

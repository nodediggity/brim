import Foundation

/// Checks a predicate the user typed by running the log tool of a booted simulator with it, the same tool the
/// streams use.
public struct LogPredicateChecker: Sendable {
    public enum Outcome: Sendable, Hashable {
        /// The log tool took the predicate, or there was nothing to check.
        case accepted
        /// The log tool turned the predicate down; `reason` is what it wrote to standard error.
        case rejected(reason: String)
        case noSimulatorBooted
        /// The check couldn't be run; `reason` is the error's description.
        case notChecked(reason: String)
    }

    public struct Rejected: Error, Hashable {
        public let reason: String

        public init(reason: String) {
            self.reason = reason
        }
    }

    private let devices: @Sendable () async throws -> [SimulatorDevice]
    private let run: @Sendable ([String]) async throws -> Void

    /// - Parameters:
    ///   - devices: The simulators there are.
    ///   - run: Runs `simctl` with the arguments, throwing `Rejected` when it turns the predicate down.
    public init(devices: @escaping @Sendable () async throws -> [SimulatorDevice], run: @escaping @Sendable ([String]) async throws -> Void) {
        self.devices = devices
        self.run = run
    }

    /// No predicate, or the default, needs no check. Throws only when cancelled.
    public func check(_ text: String) async throws(CancellationError) -> Outcome {
        guard let predicate = LogStreamCommand.override(for: text) else { return .accepted }
        do {
            guard let booted = try await devices().sortedForListing().first(where: \.isBooted) else { return .noSimulatorBooted }
            try await run(LogStreamCommand.checkArguments(udid: booted.udid, predicate: predicate))
            return .accepted
        } catch {
            // Cancelling ends simctl, which may then exit by signal rather than throw a cancellation.
            if Task.isCancelled {
                throw CancellationError()
            }
            if let rejected = error as? Rejected {
                return .rejected(reason: rejected.reason.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            return .notChecked(reason: error.localizedDescription)
        }
    }
}

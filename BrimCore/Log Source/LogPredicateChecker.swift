import Foundation

/// Checks a predicate the user typed by running the log tool of a booted simulator with it, the same tool the
/// streams use.
public struct LogPredicateChecker: Sendable {
    /// What the check found.
    public enum Outcome: Sendable, Hashable {
        /// Also when there was nothing to check.
        case accepted
        /// `reason` is what the log tool wrote to standard error.
        case rejected(reason: String)
        case noSimulatorBooted
        case notChecked(reason: String)
    }

    /// What `run` throws when the log tool turns the predicate down.
    public struct Rejected: Error, Hashable {
        public let reason: String

        public init(reason: String) {
            self.reason = reason
        }
    }

    private let devices: @Sendable () async throws -> [SimulatorDevice]
    private let run: @Sendable ([String]) async throws -> Void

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

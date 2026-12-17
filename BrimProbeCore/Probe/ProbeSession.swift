import FoundationModels
import Observation

/// A session the probe follows.
public protocol ProbeSession: AnyObject {
    var isResponding: Bool { get }
    /// Read off the probe's queue, as it can take a while.
    var transcript: Transcript { get }
    /// The session's usage so far, which grows as each request completes; `nil` where the system has none. Read off the
    /// probe's queue.
    var usageSoFar: UsageLedger.Cumulative? { get }

    /// Calls `action` once, on the changing thread just before `isResponding` next changes.
    func onRespondingChange(_ action: @escaping @Sendable () -> Void)
}

extension ProbeSession where Self: Observable {
    public func onRespondingChange(_ action: @escaping @Sendable () -> Void) {
        withObservationTracking {
            _ = isResponding
        } onChange: {
            action()
        }
    }
}

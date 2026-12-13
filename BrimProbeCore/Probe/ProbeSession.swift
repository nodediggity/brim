import FoundationModels
import Observation

/// A session the probe follows.
public protocol ProbeSession: AnyObject {
    var isResponding: Bool { get }

    /// Calls `action` once, on the changing thread just before `isResponding` next changes.
    func onRespondingChange(_ action: @escaping @Sendable () -> Void)
}

extension ProbeSession where Self: Observable {
    public func onRespondingChange(_ action: @escaping @Sendable () -> Void) {
        withObservationTracking { _ = isResponding } onChange: { action() }
    }
}

extension LanguageModelSession: ProbeSession {}

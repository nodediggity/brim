/// Applies the predicate the user typed once the log tool accepts it, and keeps what stopped it.
@MainActor
public final class LogPredicateEditor {
    /// Why a predicate wasn't applied.
    public enum Problem: Sendable, Hashable {
        case rejected(reason: String)
        case noSimulatorBooted
        case notChecked(reason: String)
    }

    public private(set) var isChecking = false
    public private(set) var problem: Problem?

    private let check: @MainActor (String) async throws(CancellationError) -> LogPredicateChecker.Outcome
    private let applyOverride: @MainActor (String?) -> Void
    private let changed: @MainActor () -> Void

    public init(
        check: @escaping @MainActor (String) async throws(CancellationError) -> LogPredicateChecker.Outcome,
        apply: @escaping @MainActor (String?) -> Void, changed: @escaping @MainActor () -> Void
    ) {
        self.check = check
        applyOverride = apply
        self.changed = changed
    }

    /// Ignored while a check runs.
    public func apply(_ text: String) async {
        guard !isChecking else { return }
        isChecking = true
        changed()
        let outcome = try? await check(text)
        isChecking = false
        switch outcome {
        case .accepted:
            problem = nil
            applyOverride(text)
        case let .rejected(reason): problem = .rejected(reason: reason)
        case .noSimulatorBooted: problem = .noSimulatorBooted
        case let .notChecked(reason): problem = .notChecked(reason: reason)
        case nil: break
        }
        changed()
    }

    /// The built-in predicate needs no check.
    public func useDefault() {
        problem = nil
        applyOverride(nil)
        changed()
    }
}

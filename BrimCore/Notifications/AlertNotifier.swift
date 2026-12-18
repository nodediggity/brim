/// Shows notifications the user allows, asking for permission the first time one is due.
@MainActor
public final class AlertNotifier {
    /// Why a notification wasn't shown. It isn't kept to show later.
    public enum Drop: Sendable, Equatable {
        case notAuthorized
        case failed
    }

    private let delivery: any NotificationDelivery
    private let dropped: @MainActor (AlertNotification, Drop) -> Void
    private var request: Task<Bool, Never>?
    /// What the user last decided, as last read; `nil` until then.
    public private(set) var authorization: NotificationAuthorization?
    /// Told when what the user decided is read and differs from what was read before.
    public var onAuthorizationChange: (@MainActor () -> Void)?

    public init(delivery: any NotificationDelivery, dropped: @escaping @MainActor (AlertNotification, Drop) -> Void) {
        self.delivery = delivery
        self.dropped = dropped
    }

    /// `isDue` is asked again once permission is known, since the user may be asked first and answer much later.
    public func post(_ notification: AlertNotification, while isDue: @MainActor () -> Bool = { true }) async {
        guard await isAllowed() else { return dropped(notification, .notAuthorized) }
        guard isDue() else { return }
        do {
            try await delivery.deliver(notification)
        } catch {
            dropped(notification, .failed)
        }
    }

    @discardableResult
    public func refreshAuthorization() async -> NotificationAuthorization {
        let current = await delivery.currentAuthorization()
        guard current != authorization else { return current }
        authorization = current
        onAuthorizationChange?()
        return current
    }

    /// Asks only while the user hasn't decided.
    public func requestAuthorization() async {
        _ = await isAllowed()
    }

    /// While the user is being asked, the system already reports a decision, so a request in flight is waited on first.
    private func isAllowed() async -> Bool {
        if let request { return await request.value }
        switch await refreshAuthorization() {
        case .authorized, .provisional: return true
        case .denied: return false
        case .undecided:
            let allowed = await ask()
            await refreshAuthorization()
            return allowed
        }
    }

    /// Notifications due while the user is asked wait for the same answer.
    private func ask() async -> Bool {
        if let request { return await request.value }
        let request = Task.immediate { await delivery.requestAuthorization() }
        self.request = request
        defer { self.request = nil }
        return await request.value
    }
}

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

    public init(delivery: any NotificationDelivery, dropped: @escaping @MainActor (AlertNotification, Drop) -> Void) {
        self.delivery = delivery
        self.dropped = dropped
    }

    public func post(_ notification: AlertNotification) async {
        guard await isAllowed() else { return dropped(notification, .notAuthorized) }
        do {
            try await delivery.deliver(notification)
        } catch {
            dropped(notification, .failed)
        }
    }

    public func refreshAuthorization() async {
        authorization = await delivery.currentAuthorization()
    }

    /// Asks only while the user hasn't decided.
    public func requestAuthorization() async {
        _ = await isAllowed()
    }

    private func isAllowed() async -> Bool {
        await refreshAuthorization()
        switch authorization {
        case .authorized, .provisional: return true
        case .denied: return false
        case .undecided, nil:
            let allowed = await ask()
            await refreshAuthorization()
            return allowed
        }
    }

    /// Notifications due while the user is asked wait for the same answer.
    private func ask() async -> Bool {
        if let request { return await request.value }
        let request = Task { await delivery.requestAuthorization() }
        self.request = request
        defer { self.request = nil }
        return await request.value
    }
}

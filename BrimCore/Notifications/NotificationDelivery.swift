/// Whether the user lets Brim show notifications.
public enum NotificationAuthorization: Sendable, Equatable {
    case undecided
    case denied
    case authorized
    /// Delivered quietly, until the user decides.
    case provisional
}

/// Where notifications are shown: the system's notification centre.
@MainActor
public protocol NotificationDelivery: AnyObject {
    func currentAuthorization() async -> NotificationAuthorization
    /// Whether the user allowed notifications; asking again once they've decided doesn't ask them.
    func requestAuthorization() async -> Bool
    func deliver(_ notification: AlertNotification) async throws
}

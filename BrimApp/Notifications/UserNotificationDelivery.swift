import BrimCore
import UserNotifications

/// The system's notification centre: it shows Brim's notifications and tells of a click on one.
final class UserNotificationDelivery: NSObject, NotificationDelivery, UNUserNotificationCenterDelegate {
    var onOpen: @MainActor (Session.Key) -> Void = { _ in }
    private let center: UNUserNotificationCenter

    /// Becomes the centre's delegate at once, so a click that launches Brim isn't missed.
    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
        super.init()
        center.delegate = self
    }

    func currentAuthorization() async -> NotificationAuthorization {
        Self.authorization(from: await center.notificationSettings().authorizationStatus)
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func deliver(_ notification: AlertNotification) async throws {
        try await center.add(UNNotificationRequest(identifier: notification.identifier, content: Self.content(for: notification), trigger: nil))
    }

    /// Shown even while Brim is the active app.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let key = Self.sessionKey(from: response.notification.request.content.userInfo) else { return }
        await open(key)
    }

    private func open(_ key: Session.Key) {
        onOpen(key)
    }

    /// Carries the session's key, so a click finds the session after Brim relaunches.
    nonisolated static func content(for notification: AlertNotification) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        var userInfo: [String: Any] = ["pid": notification.session.processID.pid, "session": notification.session.session.rawValue]
        userInfo["udid"] = notification.session.processID.udid
        content.userInfo = userInfo
        return content
    }

    nonisolated static func sessionKey(from userInfo: [AnyHashable: Any]) -> Session.Key? {
        guard let pid = userInfo["pid"] as? Int, let session = userInfo["session"] as? String else { return nil }
        return Session.Key(udid: userInfo["udid"] as? String, pid: pid, session: SessionID(rawValue: session))
    }

    nonisolated static func authorization(from status: UNAuthorizationStatus) -> NotificationAuthorization {
        switch status {
        case .notDetermined: .undecided
        case .denied: .denied
        case .provisional: .provisional
        default: .authorized
        }
    }
}

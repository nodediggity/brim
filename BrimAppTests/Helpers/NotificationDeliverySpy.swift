import BrimCore

/// A notification centre whose permission the test sets, recording what it's asked and given.
final class NotificationDeliverySpy: NotificationDelivery {
    var authorization: NotificationAuthorization
    private(set) var delivered: [AlertNotification] = []
    private(set) var requests = 0

    init(authorization: NotificationAuthorization) {
        self.authorization = authorization
    }

    func currentAuthorization() async -> NotificationAuthorization { authorization }

    func requestAuthorization() async -> Bool {
        requests += 1
        return false
    }

    func deliver(_ notification: AlertNotification) async throws { delivered.append(notification) }
}

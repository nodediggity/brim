import BrimCore
import Testing
import UserNotifications

@testable import BrimApp

struct UserNotificationDeliveryTests {
    @Test("A notification's content is its title and body, with the default sound and its session's key")
    func content() {
        let key = Session.Key(udid: "A1B2", pid: 100, session: "s1")
        let notification = AlertNotification(
            identifier: "A1B2/100/s1-critical", title: "Notes is at 88% of its context", body: "Session 1", session: key)

        let content = UserNotificationDelivery.content(for: notification)

        #expect(content.title == "Notes is at 88% of its context")
        #expect(content.body == "Session 1")
        #expect(content.sound == .default)
        #expect(UserNotificationDelivery.sessionKey(from: content.userInfo) == key)
    }

    @Test("A session on the Mac keeps having no simulator once carried in a notification")
    func keyOnTheMac() {
        let key = Session.Key(pid: 100, session: "s1")
        let notification = AlertNotification(identifier: "host/100/s1-critical", title: "T", body: "B", session: key)

        #expect(UserNotificationDelivery.sessionKey(from: UserNotificationDelivery.content(for: notification).userInfo) == key)
    }

    @Test("A notification without a session's key, such as one from an older Brim, gives none")
    func noKey() {
        #expect(UserNotificationDelivery.sessionKey(from: [:]) == nil)
        #expect(UserNotificationDelivery.sessionKey(from: ["session": "s1", "pid": "100"]) == nil)
    }

    @Test("The system's permission states map to Brim's")
    func authorization() {
        #expect(UserNotificationDelivery.authorization(from: .notDetermined) == .undecided)
        #expect(UserNotificationDelivery.authorization(from: .denied) == .denied)
        #expect(UserNotificationDelivery.authorization(from: .authorized) == .authorized)
        #expect(UserNotificationDelivery.authorization(from: .provisional) == .provisional)
    }
}

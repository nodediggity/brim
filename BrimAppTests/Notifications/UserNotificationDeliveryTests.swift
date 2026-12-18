import BrimCore
import UserNotifications
import XCTest

@testable import BrimApp

final class UserNotificationDeliveryTests: XCTestCase {
    func test_content_isTheTitleAndBodyWithTheDefaultSoundAndTheSessionsKey() {
        let key = Session.Key(udid: "A1B2", pid: 100, session: "s1")
        let notification = AlertNotification(
            identifier: "A1B2/100/s1-critical", title: "Notes is at 88% of its context", body: "Session 1", session: key)

        let content = UserNotificationDelivery.content(for: notification)

        XCTAssertEqual(content.title, "Notes is at 88% of its context")
        XCTAssertEqual(content.body, "Session 1")
        XCTAssertEqual(content.sound, .default)
        XCTAssertEqual(UserNotificationDelivery.sessionKey(from: content.userInfo), key)
    }

    func test_sessionKey_forASessionOnTheMacKeepsHavingNoSimulator() {
        let key = Session.Key(pid: 100, session: "s1")
        let notification = AlertNotification(identifier: "host/100/s1-critical", title: "T", body: "B", session: key)

        XCTAssertEqual(UserNotificationDelivery.sessionKey(from: UserNotificationDelivery.content(for: notification).userInfo), key)
    }

    func test_sessionKey_withoutASessionsKeyAsFromAnOlderBrimIsNil() {
        XCTAssertNil(UserNotificationDelivery.sessionKey(from: [:]))
        XCTAssertNil(UserNotificationDelivery.sessionKey(from: ["session": "s1", "pid": "100"]))
    }

    func test_authorization_mapsTheSystemsPermissionStatesToBrims() {
        XCTAssertEqual(UserNotificationDelivery.authorization(from: .notDetermined), .undecided)
        XCTAssertEqual(UserNotificationDelivery.authorization(from: .denied), .denied)
        XCTAssertEqual(UserNotificationDelivery.authorization(from: .authorized), .authorized)
        XCTAssertEqual(UserNotificationDelivery.authorization(from: .provisional), .provisional)
    }
}

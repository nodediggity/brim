import BrimCore
import XCTest

@MainActor
final class AlertNotifierTests: XCTestCase {
    func test_post_whenAllowedDeliversWithoutAsking() async {
        for authorization in [NotificationAuthorization.authorized, .provisional] {
            let (sut, delivery, drops) = makeSUT(authorization: authorization)

            await sut.post(notification)

            XCTAssertEqual(delivery.delivered, [notification], "\(authorization)")
            XCTAssertEqual(delivery.requests, 0, "\(authorization)")
            XCTAssertTrue(drops.received.isEmpty, "\(authorization)")
        }
    }

    func test_post_whenDeniedDropsItWithoutAsking() async {
        let (sut, delivery, drops) = makeSUT(authorization: .denied)

        await sut.post(notification)

        XCTAssertEqual(delivery.delivered, [])
        XCTAssertEqual(delivery.requests, 0)
        XCTAssertEqual(drops.received, [.notAuthorized])
    }

    func test_post_whenUndecidedAsksThenDeliversOnceAllowed() async {
        let (sut, delivery, drops) = makeSUT(authorization: .undecided, granted: true)

        await sut.post(notification)

        XCTAssertEqual(delivery.requests, 1)
        XCTAssertEqual(delivery.delivered, [notification])
        XCTAssertTrue(drops.received.isEmpty)
    }

    func test_post_whenUndecidedWithADeliveryThatAnswersAtOnceHasDeliveredBeforeItFirstWaits() {
        let (sut, delivery, _) = makeSUT(authorization: .undecided, granted: true)

        Task.immediate { await sut.post(self.notification) }

        XCTAssertEqual(delivery.requests, 1)
        XCTAssertEqual(delivery.delivered, [notification])
        XCTAssertEqual(sut.authorization, .authorized)
    }

    func test_post_whenUndecidedAndRefusedDropsIt() async {
        let (sut, delivery, drops) = makeSUT(authorization: .undecided, granted: false)

        await sut.post(notification)

        XCTAssertEqual(delivery.requests, 1)
        XCTAssertEqual(delivery.delivered, [])
        XCTAssertEqual(drops.received, [.notAuthorized])
    }

    func test_post_whileAskingWaitsForTheOneAnswerWhateverThePermissionReads() async {
        let (sut, delivery, drops) = makeSUT(authorization: .undecided, granted: true)
        delivery.holdsRequest = true
        delivery.authorizationWhileAsking = .denied
        let other = AlertNotification(identifier: "other", title: "T", body: "B", session: Session.Key(pid: 2, session: "s2"))

        let first = Task { await sut.post(notification) }
        await delivery.waitUntilRequestHeld()
        let second = Task.immediate { await sut.post(other) }
        delivery.releaseRequest()
        await first.value
        await second.value

        XCTAssertEqual(delivery.requests, 1)
        XCTAssertEqual(Set(delivery.delivered.map(\.identifier)), [notification.identifier, other.identifier])
        XCTAssertTrue(drops.received.isEmpty)
    }

    func test_post_thatStopsBeingDueWhileTheUserIsAskedIsNotShown() async {
        let (sut, delivery, drops) = makeSUT(authorization: .undecided, granted: true)
        delivery.holdsRequest = true
        var isDue = true

        let posting = Task { await sut.post(notification) { isDue } }
        await delivery.waitUntilRequestHeld()
        isDue = false
        delivery.releaseRequest()
        await posting.value

        XCTAssertEqual(delivery.delivered, [])
        XCTAssertTrue(drops.received.isEmpty)
    }

    func test_onAuthorizationChange_isToldOnlyWhenWhatTheUserDecidedChanges() async {
        let (sut, delivery, _) = makeSUT(authorization: .denied)
        var changes = 0
        sut.onAuthorizationChange = { changes += 1 }

        await sut.refreshAuthorization()
        await sut.refreshAuthorization()
        XCTAssertEqual(changes, 1)

        delivery.authorization = .authorized
        await sut.refreshAuthorization()
        XCTAssertEqual(changes, 2)
    }

    func test_post_whenDeliveryFailsDropsIt() async {
        let (sut, delivery, drops) = makeSUT(authorization: .authorized)
        delivery.deliveryError = NSError(domain: "test", code: 1)

        await sut.post(notification)

        XCTAssertEqual(drops.received, [.failed])
    }

    func test_requestAuthorization_asksOnlyWhileUndecided() async {
        for (authorization, requests) in [(NotificationAuthorization.undecided, 1), (.denied, 0), (.authorized, 0), (.provisional, 0)] {
            let (sut, delivery, _) = makeSUT(authorization: authorization)

            await sut.requestAuthorization()

            XCTAssertEqual(delivery.requests, requests, "\(authorization)")
        }
    }

    func test_refreshAuthorization_keepsWhatTheUserLastDecided() async {
        let (sut, _, _) = makeSUT(authorization: .denied)
        XCTAssertNil(sut.authorization)

        await sut.refreshAuthorization()

        XCTAssertEqual(sut.authorization, .denied)
    }

    func test_requestAuthorization_keepsTheUsersAnswer() async {
        let (sut, _, _) = makeSUT(authorization: .undecided, granted: true)

        await sut.requestAuthorization()

        XCTAssertEqual(sut.authorization, .authorized)
    }

    // MARK: - Helpers

    private let notification = AlertNotification(
        identifier: "host/1/s1-critical", title: "Notes is at 88% of its context", body: "Session 1", session: Session.Key(pid: 1, session: "s1"))

    private final class DropsSpy {
        var received: [AlertNotifier.Drop] = []
    }

    private func makeSUT(
        authorization: NotificationAuthorization, granted: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: AlertNotifier, delivery: NotificationDeliverySpy, drops: DropsSpy) {
        let delivery = NotificationDeliverySpy(authorization: authorization, granted: granted)
        let drops = DropsSpy()
        let sut = AlertNotifier(delivery: delivery) { [drops] _, drop in drops.received.append(drop) }
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(delivery, file: file, line: line)
        return (sut, delivery, drops)
    }
}

@MainActor
private final class NotificationDeliverySpy: NotificationDelivery {
    private(set) var delivered: [AlertNotification] = []
    private(set) var requests = 0
    var holdsRequest = false
    /// What the permission reads from the moment the user is asked, whatever they answer, as the system reports a
    /// decision at once; a post that reads it instead of waiting for the answer is dropped.
    var authorizationWhileAsking: NotificationAuthorization?
    var deliveryError: (any Error)?
    var authorization: NotificationAuthorization
    private let granted: Bool
    private var heldRequests: [CheckedContinuation<Void, Never>] = []

    init(authorization: NotificationAuthorization, granted: Bool) {
        self.authorization = authorization
        self.granted = granted
    }

    private let held = SpyRecord(false)

    func waitUntilRequestHeld(file: StaticString = #filePath, line: UInt = #line) async {
        await held.wait(until: { $0 }, "the request held", file: file, line: line)
    }

    func releaseRequest() {
        for request in heldRequests { request.resume() }
        heldRequests = []
        held.update { $0 = false }
    }

    func currentAuthorization() async -> NotificationAuthorization {
        authorization
    }

    func requestAuthorization() async -> Bool {
        requests += 1
        if let authorizationWhileAsking { authorization = authorizationWhileAsking }
        if holdsRequest {
            await withCheckedContinuation {
                heldRequests.append($0)
                held.update { $0 = true }
            }
        }
        if authorizationWhileAsking == nil { authorization = granted ? .authorized : .denied }
        return granted
    }

    func deliver(_ notification: AlertNotification) async throws {
        if let deliveryError { throw deliveryError }
        delivered.append(notification)
    }
}

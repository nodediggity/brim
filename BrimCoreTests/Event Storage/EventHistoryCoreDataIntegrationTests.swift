import BrimCore
import Foundation
import XCTest

final class EventHistoryCoreDataIntegrationTests: XCTestCase {
    func test_restore_givesBackWhatAnEarlierLaunchSavedAsThePolicyAllows() async throws {
        let url = try makeTemporaryDirectory().appendingPathComponent("events.sqlite")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let nowMs = now.timeIntervalSince1970 * 1000
        let tooOld = makeEvent(makeSessionStarted("old"), timestamp: nowMs - 8 * 86_400_000)
        let earlier = makeEvent(makeSessionStarted("earlier"), timestamp: nowMs - 2 * 86_400_000)
        let usage = Event.TokenUsage(total: 90, exactness: .exact)
        let today = makeEvent(makeRequestCompleted("today", "today-1", usage: usage, text: .init(prompt: "Hi")), timestamp: nowMs - 1_000)
        let todayWithoutText = makeEvent(makeRequestCompleted("today", "today-1", usage: usage), timestamp: nowMs - 1_000)

        let firstLaunch = EventHistory(store: try CoreDataEventStore(storeURL: url), now: { now })
        for event in [tooOld, earlier, today] {
            try await firstLaunch.save(event)
        }

        let secondLaunch = EventHistory(store: try CoreDataEventStore(storeURL: url), now: { now })
        let restored = try await secondLaunch.restore(retentionDays: Retention.days)

        XCTAssertEqual(restored, StoredEvents(events: [todayWithoutText]))
        let kept = try CoreDataEventStore(storeURL: url).retrieve(since: 0)
        XCTAssertEqual(kept.events, [earlier, todayWithoutText], "Expected the week kept and the older event deleted")
    }
}

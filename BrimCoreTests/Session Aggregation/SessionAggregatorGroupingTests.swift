import XCTest
import BrimCore

final class SessionAggregatorGroupingTests: XCTestCase {
    func test_groupedBySimulator_groupsSessionsByProcessAndProcessesBySimulatorMostRecentlyActiveFirst() {
        let sut = makeAggregator(applying: [
            started("100-1", origin: appA, at: 10),
            started("100-2", origin: appA, at: 20),
            started("200-1", origin: appB, at: 30),
            started("300-1", origin: appC, at: 40),
            started("400-1", origin: macApp, at: 5),
            makeEvent(makeTranscriptMeasured("100-1"), origin: appA, timestamp: 50),
        ])

        let groups = sut.groupedBySimulator

        XCTAssertEqual(groups.map(\.id), ["SIM-A", "SIM-B", "host"])
        XCTAssertEqual(groups.map(\.udid), ["SIM-A", "SIM-B", nil])
        XCTAssertEqual(groups.map(\.lastActivity), [50, 40, 5])
        XCTAssertEqual(groups[0].apps.map(\.id), ["SIM-A/100", "SIM-A/200"])
        XCTAssertEqual(groups[0].apps.map(\.appName), ["A", "B"])
        XCTAssertEqual(groups[0].apps[0].bundleID, "com.example.A")
        XCTAssertEqual(groups[0].apps[0].sessions.map(\.key.session), ["100-1", "100-2"])
        XCTAssertEqual(groups[1].apps.map(\.id), ["SIM-B/300"])
        XCTAssertEqual(groups[2].apps.map(\.id), ["host/400"])
    }

    func test_groupedBySimulator_ordersAppsAndSimulatorsActiveAtTheSameTimeByWhoseLatestActivityArrivedLast() {
        let sut = makeAggregator(applying: [
            started("300-1", origin: appC, at: 10),
            started("100-1", origin: appA, at: 10),
            started("200-1", origin: appB, at: 10),
            started("400-1", origin: macApp, at: 10),
        ])

        let groups = sut.groupedBySimulator

        XCTAssertEqual(groups.map(\.id), ["host", "SIM-A", "SIM-B"])
        XCTAssertEqual(groups[1].apps.map(\.id), ["SIM-A/200", "SIM-A/100"])
    }

    func test_groupedBySimulator_keepsARelaunchedAppApartFromItsEarlierRun() {
        let relaunchedA = Event.Origin(udid: "SIM-A", pid: 101, bundleID: "com.example.A", process: "A")
        let sut = makeAggregator(applying: [
            started("100-1", origin: appA, at: 10),
            started("101-1", origin: relaunchedA, at: 20),
        ])

        let groups = sut.groupedBySimulator

        XCTAssertEqual(groups.map(\.id), ["SIM-A"])
        XCTAssertEqual(groups[0].apps.map(\.id), ["SIM-A/101", "SIM-A/100"])
    }

    func test_groupedBySimulator_isEmptyWithoutSessions() {
        XCTAssertEqual(SessionAggregator().groupedBySimulator, [])
    }

    // MARK: - Helpers

    private let appA = Event.Origin(udid: "SIM-A", pid: 100, bundleID: "com.example.A", process: "A")
    private let appB = Event.Origin(udid: "SIM-A", pid: 200, bundleID: "com.example.B", process: "B")
    private let appC = Event.Origin(udid: "SIM-B", pid: 300, bundleID: "com.example.C", process: "C")
    private let macApp = Event.Origin(pid: 400, bundleID: "com.example.Mac", process: "Mac")

    private func started(_ session: SessionID, origin: Event.Origin, at timestamp: Double) -> Event {
        makeEvent(.sessionStarted(.init(session: session)), origin: origin, timestamp: timestamp)
    }
}

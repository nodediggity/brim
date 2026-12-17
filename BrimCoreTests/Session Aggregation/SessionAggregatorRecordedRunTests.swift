import BrimCore
import XCTest

/// A run recorded on iOS 27.1: one request without the probe (pid 34313), then the app relaunched with the probe
/// (pid 34376) and a multi-turn conversation seen by both the log and the probe.
final class SessionAggregatorRecordedRunTests: XCTestCase {
    func test_recordedRun_showsTheRelaunchedConversationOnceWhicheverSourceArrivesFirst() throws {
        let events = try recordedEvents()
        let orders = [
            ("as recorded", events),
            ("log first", events.filter { $0.source == .log } + events.filter { $0.source != .log }),
            ("probe first", events.filter { $0.source != .log } + events.filter { $0.source == .log }),
        ]

        for (label, events) in orders {
            let sut = makeAggregator(applying: events)

            let session = try XCTUnwrap(sut.session(probeKey), label)
            XCTAssertEqual(sut.session(logKey)?.key, probeKey, label)
            XCTAssertEqual(sut.foldedKeys(into: probeKey), [logKey], label)
            XCTAssertEqual(session.sources, [.log, .probe], label)
            XCTAssertEqual(session.requests.map(\.id), ["34376-1-1", "34376-1-2", "34376-1-3", "34376-1-4", "34376-1-5"], label)
            XCTAssertEqual(session.requests.map(\.sources), Array(repeating: [.log, .probe], count: 5), label)
            XCTAssertEqual(session.requests.compactMap(\.usage?.effectiveTotal), [128, 178, 224, 256, 319], label)
            XCTAssertTrue(session.requests.allSatisfy { $0.timing?.ttftMs != nil }, label)
            XCTAssertEqual(session.instructionsTokens, 67, label)
            XCTAssertTrue(session.hasEnded, label)
            XCTAssertEqual(session.contextTokens, 319, label)

            XCTAssertEqual(sut.session(firstRunKey)?.key, firstRunKey, label)
            XCTAssertEqual(sut.session(firstRunKey)?.requests.count, 1, label)
        }
    }

    // MARK: - Helpers

    private let simulator = "4AB3B4F5-1F00-42D4-A17D-480D089EDA41"
    private var probeKey: Session.Key { Session.Key(udid: simulator, pid: 34376, session: "34376-1") }
    private var logKey: Session.Key { Session.Key(udid: simulator, pid: 34376, session: "A4721AD9-47CC-47A7-B5F4-71F0167C9E4D") }
    private var firstRunKey: Session.Key { Session.Key(udid: simulator, pid: 34313, session: "D8BE75E8-0391-4284-A969-A389F75CBADA") }

    private func recordedEvents(file: StaticString = #filePath, line: UInt = #line) throws -> [Event] {
        let decoded = EventStreamMapper.map(try fixture("reconcile-ios27.1-multi-turn", file: file, line: line))
        XCTAssertEqual(decoded.errors, [], file: file, line: line)
        return decoded.events
    }
}

import XCTest
import BrimCore

/// What the bundled demo guarantees, so the menu bar and the windows have every state to show.
final class DemoSessionFixtureTests: XCTestCase {
    func test_defaultSpeed_playsThreeTimesFaster() throws {
        let sut = DemoSource(url: try bundledSessionURL())

        XCTAssertEqual(DemoSource.defaultSpeed, 3)
        XCTAssertEqual(sut.speed, 3)
    }

    func test_bundledSession_decodesSortedWithNoErrorsOrUnknownTypes() throws {
        let decoded = try bundledSession()

        XCTAssertEqual(decoded.errors, [])
        XCTAssertGreaterThan(decoded.events.count, 30)
        XCTAssertFalse(decoded.events.contains { if case .unknown = $0.payload { true } else { false } })
        XCTAssertEqual(decoded.events.map(\.timestamp), decoded.events.map(\.timestamp).sorted())
    }

    func test_bundledSession_coversSessionsOnSimulatorsWithBothExactnesses() throws {
        let sessions = makeAggregator(applying: try bundledSession().events).sessionsByRecentActivity

        XCTAssertGreaterThanOrEqual(sessions.count, 3)
        XCTAssertGreaterThanOrEqual(Set(sessions.map(\.key.processID.udid)).count, 2)
        XCTAssertEqual(Set(sessions.compactMap(\.context?.exactness)), [.exact, .counted])
        XCTAssertTrue(sessions.allSatisfy { !$0.isImplicit && $0.contextSize != nil })
    }

    func test_bundledSession_endsInOneOverflowOnTheMostRecentlyActiveSession() throws {
        let events = try bundledSession().events
        let aggregator = makeAggregator(applying: events)
        let overflowed = aggregator.sessionsByRecentActivity.filter(\.hasOverflowed)

        XCTAssertEqual(events.filter { $0.type == Event.ContextExceeded.type }.count, 1)
        XCTAssertEqual(overflowed.count, 1)
        let session = try XCTUnwrap(overflowed.first)
        XCTAssertEqual(session.key, aggregator.mostRecentlyActive?.key)
        XCTAssertEqual(ContextBudget.default.level(for: session), .exceeded)
        XCTAssertFalse(session.isResponding)
    }

    func test_bundledSession_hasConsistentUsage() throws {
        for event in try bundledSession().events {
            guard case let .requestCompleted(completed) = event.payload, let usage = completed.usage else { continue }
            XCTAssertEqual(usage.total, (usage.input ?? 0) + (usage.output ?? 0), "\(completed.request)")
            XCTAssertLessThanOrEqual(usage.cached ?? 0, usage.input ?? 0, "\(completed.request)")
        }
    }

    // MARK: - Helpers

    private func bundledSessionURL(file: StaticString = #filePath, line: UInt = #line) throws -> URL {
        try XCTUnwrap(DemoSource.bundledSessionURL, "missing demo-session.ndjson", file: file, line: line)
    }

    private func bundledSession(file: StaticString = #filePath, line: UInt = #line) throws -> EventStreamMapper.Decoded {
        EventStreamMapper.map(try Data(contentsOf: try bundledSessionURL(file: file, line: line)))
    }
}

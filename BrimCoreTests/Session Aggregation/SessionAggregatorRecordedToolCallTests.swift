import BrimCore
import XCTest

/// A tool call recorded on iOS 27.2 with the log and the probe: one request whose model ran three times.
/// The log reported each inference under one request id; the probe reported the request once, with their sum.
final class SessionAggregatorRecordedToolCallTests: XCTestCase {
    func test_recordedToolCall_showsTheContextHeldAfterTheLastInferenceWhicheverSourceArrivesFirst() throws {
        let events = try recordedEvents()
        let orders = [
            ("as recorded", events),
            ("log first", events.filter { $0.source == .log } + events.filter { $0.source != .log }),
            ("probe first", events.filter { $0.source != .log } + events.filter { $0.source == .log }),
        ]

        for (label, events) in orders {
            let sut = makeAggregator(applying: events)

            let session = try XCTUnwrap(sut.session(logKey), label)
            XCTAssertEqual(session.requests.map(\.usage), [Event.TokenUsage(input: 454, cached: 0, output: 27, total: 481, exactness: .exact)], label)
            XCTAssertEqual(
                session.contextMeasurement,
                Session.ContextMeasurement(tokens: 481, exactness: .exact, basis: .request("72069-1-1"), timestamp: probeCompletion), label)
        }
    }

    func test_recordedToolCall_timesTheRequestToItsLastInference() throws {
        let session = try XCTUnwrap(makeAggregator(applying: recordedEvents()).session(probeKey))

        XCTAssertEqual(session.requests.first?.timing?.durationMs ?? 0, 8_423, accuracy: 1)
    }

    func test_recordedToolCall_drawsABarAndRowsThatAddUpToTheContext() throws {
        let session = try XCTUnwrap(makeAggregator(applying: recordedEvents()).session(probeKey))

        let timeline = SessionTimeline(session: session, budget: .default)

        XCTAssertEqual(timeline.bars.map(\SessionTimeline.Bar.total), [481])
        XCTAssertEqual(timeline.bars.first?.shares.map { $0.tokens.count }.reduce(0, +), 481)
        XCTAssertEqual(timeline.turns.map(\SessionTimeline.Turn.prompt), [454 - 63 - 269])
        XCTAssertEqual(timeline.turns.map(\SessionTimeline.Turn.response), [27])
        XCTAssertEqual([timeline.instructions, timeline.toolDefinitions], [63, 269])
    }

    // MARK: - Helpers

    private let simulator = "B5F19BA5-DC5E-4D95-918D-93A6E0259A77"
    private var probeKey: Session.Key { Session.Key(udid: simulator, pid: 72069, session: "72069-1") }
    private let probeCompletion = 1_797_406_987_666.788
    private var logKey: Session.Key { Session.Key(udid: simulator, pid: 72069, session: "CEF3616E-3399-4D22-A27D-3FAE8828E076") }

    private func recordedEvents(file: StaticString = #filePath, line: UInt = #line) throws -> [Event] {
        let decoded = EventStreamMapper.map(try fixture("reconcile-ios27.2-tool-call", file: file, line: line))
        XCTAssertEqual(decoded.errors, [], file: file, line: line)
        return decoded.events
    }
}

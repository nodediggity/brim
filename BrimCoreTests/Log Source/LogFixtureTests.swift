import BrimCore
import XCTest

/// Real `log stream` captures of `SignalSample`, the app `BrimDemo` was carried over from, with what Instruments recorded for the same runs.
final class LogFixtureTests: XCTestCase {
    func test_logCaptures_areNDJSONWithAMessageAndATimestampOnEveryLine() throws {
        for name in Self.ios27Captures.map(\.name) + [Self.ios26Capture] {
            let lines = try logFixtureLines(name)

            XCTAssertFalse(lines.isEmpty, name)
            XCTAssertTrue(lines.allSatisfy { $0["eventMessage"] is String && $0["timestamp"] is String }, name)
        }
    }

    func test_logCaptures_haveTheTokenCountsInstrumentsShowed() throws {
        let rows = try instrumentsRequests()
        let expected = Dictionary(uniqueKeysWithValues: rows.map { ($0.turnID, $0) })
        var compared = 0

        for name in Self.ios27Captures.map(\.name) {
            for record in try instrumentRecords(name) where record.event == "response_complete" {
                let row = try XCTUnwrap(expected[record.turn], "turn \(record.turn) in \(name) missing from Instruments")
                XCTAssertEqual(Int(record.data["consumedTokenCount"] ?? ""), row.prompt, "\(name) \(record.turn)")
                XCTAssertEqual(Int(record.data["generatedTokenCount"] ?? ""), row.response, "\(name) \(record.turn)")
                XCTAssertEqual(Int(record.data["cachedTokenCount"] ?? ""), row.cached, "\(name) \(record.turn)")
                compared += 1
            }
        }

        XCTAssertEqual(compared, rows.filter { !$0.failed }.count)
    }

    func test_overflowCapture_endsWithAResponseErrorWithoutCounts() throws {
        let error = try XCTUnwrap(try instrumentRecords("log-ios27.1-overflow").last)

        XCTAssertEqual(error.event, "response_error")
        XCTAssertEqual(error.data["errorMessage"]?.contains("exceeded the model's context size"), true)
        XCTAssertNil(error.data["consumedTokenCount"])
    }

    func test_ios26Capture_hasOnlySessionSignpostsAndNoCounts() throws {
        let lines = try logFixtureLines(Self.ios26Capture)

        XCTAssertTrue(lines.allSatisfy { $0["category"] as? String == "session" && $0["eventType"] as? String == "signpostEvent" })
        XCTAssertFalse(lines.contains { ($0["eventMessage"] as? String ?? "").contains("TokenCount") })
    }

    // MARK: - Parsed

    func test_parsingEachIOS27Capture_givesTheRequestsInstrumentsShowed() throws {
        let expectedRows = try instrumentsRequests()

        for (name, scenario) in Self.ios27Captures {
            let (events, diagnostics) = try parseLogFixture(name)
            let session = try XCTUnwrap(singleSession(events, name))
            let expected = expectedRows.filter { $0.scenario == scenario }

            XCTAssertEqual(diagnostics.unrecognisedLines, 0, name)
            XCTAssertTrue(events.allSatisfy { $0.source == .log && $0.origin.udid == anyUDID && $0.origin.process == "SignalSample" }, name)
            XCTAssertEqual(session.requests.map(\.id.rawValue), expected.map(\.turnID), name)
            XCTAssertFalse(session.isResponding, name)
            for (request, row) in zip(session.requests, expected) {
                XCTAssertTrue(request.isCompleted, "\(name) \(row.turnID)")
                XCTAssertEqual(request.timing?.durationMs ?? 0, Double(row.durationMs), accuracy: 15, "duration \(name) \(row.turnID)")
                if row.failed {
                    XCTAssertNil(request.usage, "\(name) \(row.turnID)")
                } else {
                    XCTAssertEqual(
                        request.usage,
                        Event.TokenUsage(input: row.prompt, cached: row.cached, output: row.response, total: row.total, exactness: .exact),
                        "\(name) \(row.turnID)")
                    XCTAssertEqual(request.timing?.ttftMs ?? 0, Double(row.ttftMs), accuracy: 15, "time to first token \(name) \(row.turnID)")
                }
            }
            if let last = expected.last(where: { !$0.failed }) {
                XCTAssertEqual(session.contextTokens, last.total, name)
                XCTAssertEqual(session.contextMeasurement?.exactness, .exact, name)
            }
        }
    }

    func test_parsingTheMultiTurnCapture_takesTheContextSizeTheProcessLogged() throws {
        let (events, _) = try parseLogFixture("log-ios27.1-multi-turn")
        let session = try XCTUnwrap(singleSession(events))
        XCTAssertEqual(completedRequests(events).map(\.contextSize), Array(repeating: 4096, count: 5))
        XCTAssertEqual(session.contextSize, 4096)
        XCTAssertTrue(session.isImplicit)
        XCTAssertEqual(ContextBudget.default.level(for: session), .ok)
    }

    func test_parsingTheOverflowCapture_marksItsSessionExceededWithoutACount() throws {
        let (events, _) = try parseLogFixture("log-ios27.1-overflow")
        let session = try XCTUnwrap(singleSession(events))
        let exceeded = events.compactMap { if case .contextExceeded(let exceeded) = $0.payload { exceeded } else { nil } }

        XCTAssertEqual(exceeded.map(\.session), ["45F47C86-050F-492F-85E7-277C0B8852FC"])
        XCTAssertEqual(exceeded.map(\.tokenCount), [nil])
        XCTAssertTrue(session.hasOverflowed)
        XCTAssertEqual(session.contextTokens, 3294)
        XCTAssertEqual(ContextBudget.default.level(for: session), .exceeded)
    }

    func test_parsingTheToolCallErrorCapture_completesItsRequestWithoutAnOverflow() throws {
        let (events, _) = try parseLogFixture("log-ios27.1-tool-call-error")
        let session = try XCTUnwrap(singleSession(events))

        XCTAssertFalse(events.contains { $0.type == Event.ContextExceeded.type })
        XCTAssertEqual(session.requests.count, 1)
        XCTAssertNil(session.requests.first?.usage)
        XCTAssertFalse(session.hasOverflowed)
    }

    func test_parsingTheIOS26Capture_givesTimedRequestsWithoutUsage() throws {
        let (events, diagnostics) = try parseLogFixture(Self.ios26Capture)
        let session = try XCTUnwrap(singleSession(events))

        XCTAssertEqual(diagnostics.unrecognisedLines, 0)
        XCTAssertEqual(session.requests.count, 5)
        XCTAssertTrue(session.requests.allSatisfy { $0.isCompleted && $0.usage == nil && ($0.timing?.durationMs ?? 0) > 0 })
        XCTAssertNil(session.contextTokens)
        XCTAssertEqual(ContextBudget.default.level(for: session), .unknown)
    }

    // MARK: - Helpers

    private static let ios27Captures = [
        (name: "log-ios27.1-single-turn", scenario: "single-turn"),
        (name: "log-ios27.1-multi-turn", scenario: "multi-turn"),
        (name: "log-ios27.1-structured-schema-in-prompt", scenario: "structured-schema-in-prompt"),
        (name: "log-ios27.1-structured-schema-omitted", scenario: "structured-schema-omitted"),
        (name: "log-ios27.1-long-instructions", scenario: "long-instructions"),
        (name: "log-ios27.1-tool-call-error", scenario: "tool-call"),
        (name: "log-ios27.1-overflow", scenario: "overflow"),
    ]
    private static let ios26Capture = "log-ios26.5-multi-turn"

    private struct InstrumentsRequest {
        var scenario: String
        var turnID: String
        var prompt: Int
        var response: Int
        var total: Int
        var cached: Int
        var durationMs: Int
        var ttftMs: Int
        var failed: Bool
    }

    private func instrumentsRequests() throws -> [InstrumentsRequest] {
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: fixture("instruments-ios27.1-expected", type: "json")) as? [String: Any])
        let rows = try XCTUnwrap(root["requests"] as? [[String: Any]])
        return rows.map {
            InstrumentsRequest(
                scenario: $0["scenario"] as? String ?? "", turnID: $0["turnID"] as? String ?? "",
                prompt: $0["promptTokens"] as? Int ?? -1, response: $0["responseTokens"] as? Int ?? -1,
                total: $0["totalTokens"] as? Int ?? -1, cached: $0["cachedTokens"] as? Int ?? -1,
                durationMs: $0["durationMs"] as? Int ?? -1, ttftMs: $0["ttftMs"] as? Int ?? -1,
                failed: $0["error"] is String)
        }
    }

    private func fixtureLines(_ name: String) throws -> [Substring] {
        try String(decoding: fixture(name), as: UTF8.self).split(separator: "\n")
    }

    private func logFixtureLines(_ name: String) throws -> [[String: Any]] {
        try fixtureLines(name).map {
            try XCTUnwrap(try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
    }

    /// `Instrument` messages read without the parser: `REQ|RSP,<event>,<request>,<turn>,<session>::<body>`.
    private func instrumentRecords(_ name: String) throws -> [(turn: String, event: String, data: [String: String])] {
        try logFixtureLines(name).compactMap { line in
            guard line["category"] as? String == "Instrument", let message = line["eventMessage"] as? String,
                let separator = message.range(of: "::")
            else { return nil }
            let ids = message[..<separator.lowerBound].split(separator: ",")
            let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(message[separator.upperBound...].utf8)) as? [String: Any])
            return (String(ids[3]), body["event"] as? String ?? "", body["data"] as? [String: String] ?? [:])
        }
    }

    private func parseLogFixture(_ name: String) throws -> (events: [Event], diagnostics: FoundationModelsLogParser.Diagnostics) {
        var parser = makeLogParser()
        let events = try fixtureLines(name).flatMap { parser.parse(line: String($0)) }
        return (events, parser.diagnostics)
    }

    private func singleSession(_ events: [Event], _ name: String = "", file: StaticString = #filePath, line: UInt = #line) -> Session? {
        let sessions = makeAggregator(applying: events).sessionsByRecentActivity
        XCTAssertEqual(sessions.count, 1, "one framework session in \(name)", file: file, line: line)
        return sessions.first
    }
}

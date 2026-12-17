import BrimCore
import Foundation
import XCTest

final class SessionSummaryTests: XCTestCase {
    func test_encoded_writesEveryKnownFieldPrettyPrintedWithSortedKeysAndATrailingNewline() throws {
        let data = try encoded(makeFullSession(), foldedKeys: [Session.Key(udid: "SIM-A", pid: 4242, session: "log-s1")], device: iPhone)

        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            """
            {
              "app" : {
                "bundleID" : "com.example.RecipeRemix",
                "name" : "RecipeRemix",
                "pid" : 4242
              },
              "capturedText" : true,
              "contextExactness" : "counted",
              "contextSize" : 4096,
              "contextUsed" : 900,
              "device" : {
                "name" : "iPhone 17 Pro",
                "runtime" : "iOS 27.1",
                "udid" : "SIM-A"
              },
              "endedAt" : "2027-01-15T08:01:00Z",
              "exportedAt" : "2027-01-15T08:02:00Z",
              "fill" : 0.22,
              "format" : "brim-session-summary",
              "level" : "ok",
              "mergedSessions" : [
                "log-s1"
              ],
              "model" : "apple-foundation",
              "requests" : [
                {
                  "cached" : 100,
                  "durationMs" : 1500,
                  "exactness" : "exact",
                  "growth" : 500,
                  "input" : 400,
                  "number" : 1,
                  "output" : 100,
                  "sources" : [
                    "log",
                    "probe"
                  ],
                  "total" : 500,
                  "ttftMs" : 300
                },
                {
                  "durationMs" : 2000,
                  "exactness" : "counted",
                  "growth" : 400,
                  "input" : 700,
                  "number" : 2,
                  "output" : 200,
                  "prompt" : "Hi",
                  "response" : "Hello",
                  "sources" : [
                    "log"
                  ],
                  "total" : 900
                }
              ],
              "session" : "s1",
              "setup" : {
                "exactness" : "counted",
                "instructions" : 120,
                "toolCount" : 2,
                "toolDefinitions" : 80
              },
              "sources" : [
                "log",
                "probe"
              ],
              "startedAt" : "2027-01-15T08:00:00Z",
              "title" : "Trip planner chat",
              "version" : 1
            }

            """)
    }

    func test_encoded_leavesOutWhatIsUnknown() throws {
        let session = Session(key: Session.Key(pid: 7, session: "s1"), isImplicit: true, startedAt: startMs, lastActivity: startMs)

        XCTAssertEqual(
            try json(session),
            [
                "app": ["pid": 7] as [String: Any],
                "capturedText": false,
                "device": [String: Any](),
                "exportedAt": "2027-01-15T08:02:00Z",
                "format": "brim-session-summary",
                "level": "unknown",
                "mergedSessions": [String](),
                "requests": [Any](),
                "session": "s1",
                "sources": [String](),
                "startedAt": "2027-01-15T08:00:00Z",
                "title": "Session 1",
                "version": 1,
            ] as NSDictionary)
    }

    func test_encoded_givesOnlyTheSimulatorsIdWhenItIsNotListed() throws {
        let session = Session(key: Session.Key(udid: "SIM-B", pid: 7, session: "s1"), isImplicit: false, startedAt: startMs, lastActivity: startMs)

        XCTAssertEqual(try json(session)["device"] as? NSDictionary, ["udid": "SIM-B"])
    }

    func test_encoded_listsTheFoldedSessionsSorted() throws {
        let keys = ["b", "a"].map { Session.Key(pid: 7, session: SessionID(rawValue: $0)) }

        XCTAssertEqual(try json(makeFullSession(), foldedKeys: keys)["mergedSessions"] as? [String], ["a", "b"])
    }

    func test_encoded_givesTheSetupWhenOnlyTheInstructionsAreKnown() throws {
        let session = Session(key: key, instructionsTokens: 120, isImplicit: false, startedAt: startMs, lastActivity: startMs)

        XCTAssertEqual(try json(session)["setup"] as? NSDictionary, ["instructions": 120, "exactness": "counted"])
    }

    func test_encoded_givesTheOverflowAndItsRequest() throws {
        var requests = makeRequests()
        requests[1].startedAt = startMs + 5_000
        let session = Session(
            key: key, contextSize: 4096, isImplicit: false, startedAt: startMs, lastActivity: startMs + 9_000, requests: requests,
            overflow: Session.Overflow(tokenCount: 4200, contextSize: 4096, timestamp: startMs + 6_000))

        let summary = try json(session)

        XCTAssertEqual(summary["overflow"] as? NSDictionary, ["request": 2, "tokenCount": 4200, "contextSize": 4096])
        XCTAssertEqual(summary["level"] as? String, "exceeded")
    }

    func test_encoded_roundsTheFillToThreeDecimalsAndTakesTheLevelFromTheThresholds() throws {
        let session = Session(
            key: key, contextSize: 3000, isImplicit: false, startedAt: startMs, lastActivity: startMs,
            contextMeasurement: Session.ContextMeasurement(tokens: 1000, exactness: .exact, basis: .request("r1"), timestamp: startMs))

        let summary = try json(session, budget: ContextBudget(warning: 0.3, critical: 0.5)!)

        XCTAssertEqual(summary["fill"] as? Double, 0.333)
        XCTAssertEqual(summary["level"] as? String, "warning")
    }

    func test_encoded_givesARequestWithoutUsageOnlyItsNumberAndSources() throws {
        let session = Session(
            key: key, isImplicit: false, startedAt: startMs, lastActivity: startMs,
            requests: [Session.Request(id: "r1", startedAt: startMs, sources: [.log])])

        XCTAssertEqual(try json(session)["requests"] as? [NSDictionary], [["number": 1, "sources": ["log"]]])
    }

    func test_encoded_marksAFailedRequest() throws {
        let session = Session(
            key: key, isImplicit: false, startedAt: startMs, lastActivity: startMs,
            requests: failing([Session.Request(id: "r1", startedAt: startMs, sources: [.log])], 1))

        XCTAssertEqual(try json(session)["requests"] as? [NSDictionary], [["number": 1, "sources": ["log"], "failed": true]])
    }

    // MARK: - Helpers

    /// 2027-01-15 08:00 UTC.
    private let startMs: Double = 1_800_000_000_000
    private let key = Session.Key(udid: "SIM-A", pid: 4242, session: "s1")
    private let iPhone = makeDevice(
        udid: "SIM-A", name: "iPhone 17 Pro", state: "Booted", runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1"))

    private func encoded(
        _ session: Session, foldedKeys: [Session.Key] = [], device: SimulatorDevice? = nil, budget: ContextBudget = .default
    ) throws -> Data {
        try SessionSummary.encoded(
            session, foldedKeys: foldedKeys, title: session.key == key ? "Trip planner chat" : "Session 1", device: device,
            budget: budget, exportedAt: Date(timeIntervalSince1970: (startMs + 120_000) / 1000))
    }

    private func json(_ session: Session, foldedKeys: [Session.Key] = [], budget: ContextBudget = .default) throws -> NSDictionary {
        let data = try encoded(session, foldedKeys: foldedKeys, budget: budget)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    private func makeRequests() -> [Session.Request] {
        [
            Session.Request(
                id: "r1", startedAt: startMs, completedAt: startMs + 1_500,
                usage: Event.TokenUsage(input: 400, cached: 100, output: 100, total: 500, exactness: .exact),
                timing: Event.RequestTiming(durationMs: 1_500, ttftMs: 300), sources: [.probe, .log]),
            Session.Request(
                id: "r2", startedAt: startMs + 2_000, completedAt: startMs + 4_000,
                usage: Event.TokenUsage(input: 700, output: 200, total: 900, exactness: .counted),
                timing: Event.RequestTiming(durationMs: 2_000), text: Event.RequestText(prompt: "Hi", response: "Hello"), sources: [.log]),
        ]
    }

    private func makeFullSession() -> Session {
        Session(
            key: key, bundleID: "com.example.RecipeRemix", process: "RecipeRemix", sources: [.probe, .log], model: "apple-foundation",
            contextSize: 4096, toolCount: 2, instructionsTokens: 120, toolDefinitionsTokens: 80, setupMeasured: true, isImplicit: false,
            startedAt: startMs, lastActivity: startMs + 4_000, endedAt: startMs + 60_000, requests: makeRequests(),
            contextMeasurement: Session.ContextMeasurement(tokens: 900, exactness: .counted, basis: .request("r1"), timestamp: startMs + 4_000))
    }
}

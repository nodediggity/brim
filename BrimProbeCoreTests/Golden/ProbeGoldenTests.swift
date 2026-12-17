import BrimProbeCore
import XCTest

final class ProbeGoldenTests: XCTestCase {
    func test_normalize_masksWhatDiffersPerRunAndRenamesIDs() {
        let normalized = ProbeGolden.normalize([
            event(.sessionStarted(session: "4242-7", model: "system", contextSize: 4_096)),
            event(.requestStarted(session: "4242-7", request: "4242-7-3")),
            completed("4242-7-3", of: "4242-7", input: 79, output: 33, contextSize: 4_096),
            event(.sessionEnded(session: "4242-7")),
        ])

        XCTAssertEqual(
            normalized,
            [
                normalizedEvent(.sessionStarted(session: "s1", model: "system", contextSize: nil)),
                normalizedEvent(.requestStarted(session: "s1", request: "s1-r1")),
                normalizedEvent(
                    .requestCompleted(
                        .init(
                            session: "s1", request: "s1-r1", usage: .init(input: 79, cached: 0, output: 33, total: 112, exactness: .exact),
                            durationMs: 0))),
                normalizedEvent(.sessionEnded(session: "s1")),
            ])
    }

    func test_normalize_numbersSessionsInTheOrderTheyStart() {
        let normalized = ProbeGolden.normalize([
            event(.sessionStarted(session: "4242-9", model: "system", contextSize: nil)),
            event(.sessionStarted(session: "4242-2", model: "system", contextSize: nil)),
            event(.requestStarted(session: "4242-2", request: "4242-2-1")),
            event(.requestStarted(session: "4242-9", request: "4242-9-1")),
        ])

        XCTAssertEqual(order(of: normalized), ["s1 started", "s1-r1 started", "s2 started", "s2-r1 started"])
    }

    func test_normalize_putsEventsInACanonicalOrder() {
        let normalized = ProbeGolden.normalize(arrivingOutOfOrder())

        XCTAssertEqual(
            order(of: normalized),
            [
                "loaded", "hooked",
                "s1 started", "s1 setup",
                "s1-r1 started", "s1-r1 completed", "s1 transcript 3",
                "s1-r2 started", "s1 overflow", "s1-r2 completed",
                "s1 ended",
            ])
    }

    func test_normalize_keepsTheArrivalOrderOfEventsInTheSamePlace() {
        let normalized = ProbeGolden.normalize([
            event(.sessionStarted(session: "4242-1", model: "system", contextSize: nil)),
            event(.setupMeasured(.init(session: "4242-1", instructions: 6))),
            event(.setupMeasured(.init(session: "4242-1", outputFormat: 9))),
        ])

        XCTAssertEqual(
            normalized.map(\.payload),
            [
                .sessionStarted(session: "s1", model: "system", contextSize: nil),
                .setupMeasured(.init(session: "s1", instructions: 6)),
                .setupMeasured(.init(session: "s1", outputFormat: 9)),
            ])
    }

    func test_normalize_leavesNormalisedEventsAsTheyAre() {
        let normalized = ProbeGolden.normalize(arrivingOutOfOrder())

        XCTAssertEqual(ProbeGolden.normalize(normalized), normalized)
    }

    func test_compare_findsNoDifferenceBetweenEqualRuns() {
        let run = ProbeGolden.normalize(arrivingOutOfOrder())

        XCTAssertEqual(ProbeGolden.compare(run, golden: run), [])
    }

    func test_compare_toleratesTokenDriftButNotMore() {
        let golden = normalized(completed("4242-1-1", input: 79, output: 33))

        XCTAssertEqual(ProbeGolden.compare(normalized(completed("4242-1-1", input: 79, output: 29)), golden: golden), [])
        XCTAssertEqual(
            ProbeGolden.compare(normalized(completed("4242-1-1", input: 79, output: 60)), golden: golden),
            ["line 1 (s1-r1): output 60, expected 33 ± tolerance"])
    }

    func test_compare_toleratesTheLargerOf16TokensOrAQuarter() {
        let first = completed("4242-1-1", input: 79, output: 33)
        let golden = normalized(first, completed("4242-1-2", input: 201, output: 10), completed("4242-1-3", input: 100, output: 10))

        let within = normalized(first, completed("4242-1-2", input: 252, output: 10), completed("4242-1-3", input: 100, output: 26))
        let beyond = normalized(first, completed("4242-1-2", input: 253, output: 10), completed("4242-1-3", input: 100, output: 27))

        XCTAssertEqual(ProbeGolden.compare(within, golden: golden), [])
        XCTAssertEqual(
            ProbeGolden.compare(beyond, golden: golden),
            [
                "line 2 (s1-r2): input 253, expected 201 ± tolerance",
                "line 3 (s1-r3): output 27, expected 10 ± tolerance",
            ])
    }

    func test_compare_needsASessionsFirstInputExactly() {
        let golden = normalized(completed("4242-1-1", input: 79, output: 33), completed("4242-1-2", input: 143, output: 35))

        let first = normalized(completed("4242-1-1", input: 80, output: 33), completed("4242-1-2", input: 143, output: 35))
        let later = normalized(completed("4242-1-1", input: 79, output: 33), completed("4242-1-2", input: 133, output: 35))

        XCTAssertEqual(ProbeGolden.compare(first, golden: golden), ["line 1 (s1-r1): input 80, expected exactly 79"])
        XCTAssertEqual(ProbeGolden.compare(later, golden: golden), [])
    }

    func test_compare_toleratesACountedFirstInputAsItHoldsWhatTheModelWrote() {
        let golden = normalized(completed("4242-1-1", input: 400, output: 30, exactness: .counted))

        let drifted = normalized(completed("4242-1-1", input: 410, output: 30, exactness: .counted))

        XCTAssertEqual(ProbeGolden.compare(drifted, golden: golden), [])
    }

    func test_compare_needsTheSameExactness() {
        let golden = normalized(completed("4242-1-1", input: 79, output: 33))

        let estimated = normalized(completed("4242-1-1", input: 79, output: 33, exactness: .estimated))

        XCTAssertEqual(ProbeGolden.compare(estimated, golden: golden), ["line 1 (s1-r1): exactness estimated, expected exact"])
    }

    func test_compare_checksTheTotalAddsUp() {
        let golden = normalized(completed("4242-1-1", input: 79, output: 33))

        let run = normalized(completed("4242-1-1", input: 79, output: 33, total: 115))

        XCTAssertEqual(ProbeGolden.compare(run, golden: golden), ["line 1 (s1-r1): total 115 ≠ input 79 + output 33"])
    }

    func test_compare_needsUsageWhereTheGoldenHasIt() {
        let golden = normalized(completed("4242-1-1", input: 79, output: 33))

        let run = normalized(event(.requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 1))))

        XCTAssertEqual(ProbeGolden.compare(run, golden: golden).count, 1)
        XCTAssertEqual(ProbeGolden.compare(run, golden: golden).first?.hasPrefix("line 1: expected "), true)
    }

    func test_compare_needsSetupMeasurementsExactly() {
        let golden = normalized(event(.setupMeasured(.init(session: "4242-1", instructions: 67, toolDefinitions: 120, toolCount: 2))))

        let run = normalized(event(.setupMeasured(.init(session: "4242-1", instructions: 68, toolDefinitions: 120, toolCount: 2))))

        XCTAssertEqual(ProbeGolden.compare(run, golden: golden).count, 1)
    }

    func test_compare_toleratesATranscriptsTokensButNotItsEntries() {
        let golden = normalized(event(.transcriptMeasured(session: "4242-1", tokens: 300, entries: 5)))

        let drifted = normalized(event(.transcriptMeasured(session: "4242-1", tokens: 340, entries: 5)))
        let longer = normalized(event(.transcriptMeasured(session: "4242-1", tokens: 300, entries: 6)))
        let tooFar = normalized(event(.transcriptMeasured(session: "4242-1", tokens: 400, entries: 5)))

        XCTAssertEqual(ProbeGolden.compare(drifted, golden: golden), [])
        XCTAssertEqual(ProbeGolden.compare(longer, golden: golden).count, 1)
        XCTAssertEqual(ProbeGolden.compare(tooFar, golden: golden).count, 1)
    }

    func test_compare_toleratesAnOverflowsTokenCountButNotItsContextSize() {
        let golden = normalized(event(.contextExceeded(session: "4242-1", tokenCount: 4_099, contextSize: 4_096)))

        let drifted = normalized(event(.contextExceeded(session: "4242-1", tokenCount: 4_120, contextSize: 4_096)))
        let otherSize = normalized(event(.contextExceeded(session: "4242-1", tokenCount: 4_099, contextSize: 8_192)))
        let uncounted = normalized(event(.contextExceeded(session: "4242-1", tokenCount: nil, contextSize: 4_096)))

        XCTAssertEqual(ProbeGolden.compare(drifted, golden: golden), [])
        XCTAssertEqual(ProbeGolden.compare(otherSize, golden: golden).count, 1)
        XCTAssertEqual(ProbeGolden.compare(uncounted, golden: golden).count, 1)
    }

    func test_compare_needsTheSamePrompts() {
        let golden = normalized(captured(prompt: "Name a colour.", response: "Blue."))

        XCTAssertEqual(
            ProbeGolden.compare(normalized(captured(prompt: "Name a color.", response: "Blue.")), golden: golden),
            [#"line 1 (s1-r1): prompt "Name a color.", expected "Name a colour.""#])
    }

    func test_compare_needsTheSameTruncation() {
        let golden = normalized(captured(prompt: "Name a colour.", response: "Blue."))

        XCTAssertEqual(
            ProbeGolden.compare(normalized(captured(prompt: "Name a colour.", response: "Blue.", truncated: true)), golden: golden),
            ["line 1 (s1-r1): truncated, expected not"])
    }

    func test_compare_needsAResponseOnlyWhereTheGoldenHasOne() {
        let golden = normalized(captured(prompt: "Name a colour.", response: "Blue."), captured(prompt: "Again.", response: nil, request: "4242-1-2"))

        let otherWords = normalized(
            captured(prompt: "Name a colour.", response: "Green, perhaps."), captured(prompt: "Again.", response: nil, request: "4242-1-2"))
        let swapped = normalized(captured(prompt: "Name a colour.", response: nil), captured(prompt: "Again.", response: "Red.", request: "4242-1-2"))

        XCTAssertEqual(ProbeGolden.compare(otherWords, golden: golden), [])
        XCTAssertEqual(
            ProbeGolden.compare(swapped, golden: golden),
            [
                "line 1 (s1-r1): no response, expected one",
                "line 2 (s1-r2): a response, expected none",
            ])
    }

    func test_compare_needsTextOnlyWhereTheGoldenHasIt() {
        let golden = normalized(captured(prompt: "Name a colour.", response: "Blue."))

        let run = normalized(completed("4242-1-1", input: 79, output: 33))

        XCTAssertEqual(ProbeGolden.compare(run, golden: golden), ["line 1 (s1-r1): no text, expected some"])
        XCTAssertEqual(ProbeGolden.compare(golden, golden: run), ["line 1 (s1-r1): text, expected none"])
    }

    func test_compare_namesMissingAndUnexpectedEvents() {
        let golden = normalized(completed("4242-1-1", input: 79, output: 33))

        XCTAssertEqual(ProbeGolden.compare([], golden: golden).first?.hasPrefix(#"line 1: missing {"#), true)
        XCTAssertEqual(ProbeGolden.compare(golden + golden, golden: golden).first?.hasPrefix(#"line 2: unexpected {"#), true)
    }

    func test_compare_needsTheSameOrigin() {
        let golden = normalized(event(.sessionEnded(session: "4242-1")))

        var run = golden
        run[0].origin.process = "Notes"

        XCTAssertEqual(ProbeGolden.compare(run, golden: golden).count, 1)
    }

    func test_goldenFiles_areNormalised() throws {
        for url in try GoldenFiles.all(prefix: "golden-") {
            let golden = try GoldenEventFile.read(url)
            XCTAssertEqual(ProbeGolden.normalize(golden), golden, url.lastPathComponent)
        }
    }

    func test_goldenFiles_coverTheRunsWithTheirCaptures() throws {
        let runs = ["multi-turn", "multi-turn-captured", "overflow", "structured-schema-in-prompt", "tool-call"]
        let names = Set(try GoldenFiles.all(prefix: "").map(\.lastPathComponent))

        XCTAssertEqual(names, Set(runs.flatMap { ["golden-ios27.2-\($0).ndjson", "capture-ios27.2-\($0).ndjson"] }))
    }

    func test_captures_matchTheirGoldenFiles() throws {
        for url in try GoldenFiles.all(prefix: "capture-") {
            let golden = GoldenFiles.directory.appendingPathComponent(url.lastPathComponent.replacingOccurrences(of: "capture-", with: "golden-"))
            let differences = ProbeGolden.compare(ProbeGolden.normalize(try GoldenEventFile.read(url)), golden: try GoldenEventFile.read(golden))
            XCTAssertEqual(differences, [], url.lastPathComponent)
        }
    }

    // MARK: - Helpers

    private let origin = ProbeEvent.Origin(udid: "6D2C-11", pid: 4242, bundleID: "sh.brim.BrimDemo", process: "BrimDemo")

    private func event(_ payload: ProbeEvent.Payload) -> ProbeEvent {
        ProbeEvent(time: Date(timeIntervalSince1970: 1_760_178_000), origin: origin, payload: payload)
    }

    private func normalizedEvent(_ payload: ProbeEvent.Payload) -> ProbeEvent {
        ProbeEvent(
            time: Date(timeIntervalSince1970: 0), origin: .init(udid: nil, pid: 0, bundleID: "sh.brim.BrimDemo", process: "BrimDemo"),
            payload: payload)
    }

    private func normalized(_ events: ProbeEvent...) -> [ProbeEvent] {
        ProbeGolden.normalize(events)
    }

    private func completed(
        _ request: String, of session: String = "4242-1", input: Int, output: Int, total: Int? = nil,
        exactness: ProbeEvent.Usage.Exactness = .exact, contextSize: Int? = nil
    ) -> ProbeEvent {
        event(
            .requestCompleted(
                .init(
                    session: session, request: request,
                    usage: .init(input: input, cached: 0, output: output, total: total ?? input + output, exactness: exactness),
                    durationMs: 1_234.5, contextSize: contextSize)))
    }

    private func captured(prompt: String?, response: String?, truncated: Bool = false, request: String = "4242-1-1") -> ProbeEvent {
        event(
            .requestCompleted(
                .init(
                    session: "4242-1", request: request,
                    usage: .init(input: 79, cached: 0, output: 33, total: 112, exactness: .exact),
                    durationMs: 1_234.5, text: .init(prompt: prompt, response: response, truncated: truncated))))
    }

    /// As they can arrive: the setup measured after the first request, the second request started before the
    /// first completed, an overflow before the request it ended, and the statuses between the sessions' events.
    private func arrivingOutOfOrder() -> [ProbeEvent] {
        [
            event(.status(.init(state: .loaded))),
            event(.sessionStarted(session: "4242-1", model: "system", contextSize: nil)),
            event(.requestStarted(session: "4242-1", request: "4242-1-1")),
            event(.requestStarted(session: "4242-1", request: "4242-1-2")),
            completed("4242-1-1", input: 10, output: 5),
            event(.transcriptMeasured(session: "4242-1", tokens: 15, entries: 3)),
            event(.setupMeasured(.init(session: "4242-1", instructions: 6))),
            event(.contextExceeded(session: "4242-1", tokenCount: 4_099, contextSize: 4_096)),
            event(.requestCompleted(.init(session: "4242-1", request: "4242-1-2", durationMs: 3))),
            event(.sessionEnded(session: "4242-1")),
            event(.status(.init(state: .hooked))),
        ]
    }

    private func order(of events: [ProbeEvent]) -> [String] {
        events.map { event in
            switch event.payload {
            case .status(let status): status.state.rawValue
            case .sessionStarted(let session, _, _): "\(session) started"
            case .setupMeasured(let measured): "\(measured.session) setup"
            case .requestStarted(_, let request): "\(request) started"
            case .contextExceeded(let session, _, _): "\(session) overflow"
            case .requestCompleted(let completed): "\(completed.request) completed"
            case .transcriptMeasured(let session, _, let entries): "\(session) transcript \(entries)"
            case .sessionEnded(let session): "\(session) ended"
            }
        }
    }
}

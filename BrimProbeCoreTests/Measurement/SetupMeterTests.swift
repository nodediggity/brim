import BrimProbeCore
import FoundationModels
import Synchronization
import XCTest

@MainActor
final class SetupMeterTests: XCTestCase {
    func test_requestEnded_measuresTheInstructionsTheirToolsAndTheOutputFormat() {
        let (sut, reports, log) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 2), structuredPrompt(), response()])

        requestEnded(sut, "s1", session)

        wait(reports, for: 1)
        XCTAssertEqual(reports.measured, [.init(session: "s1", instructions: 54, toolDefinitions: 269, toolCount: 2, outputFormat: 167)])
        XCTAssertEqual(log.lines(containing: "setup:"), ["session s1 setup: instructions=54 tools=269 (2) outputFormat=167 took 0.0s"])
    }

    func test_requestEnded_countsNoToolsForInstructionsWithout() {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 0), prompt(), response()])

        requestEnded(sut, "s1", session)

        wait(reports, for: 1)
        XCTAssertEqual(reports.measured, [.init(session: "s1", instructions: 54)])
        XCTAssertEqual(model.countsAsked.count, 1)
    }

    func test_requestEnded_logsWhatItDidntCountAsMinusOne() {
        let (sut, reports, log) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 0), prompt(), response()])

        requestEnded(sut, "s1", session)

        wait(reports, for: 1)
        XCTAssertEqual(log.lines(containing: "setup:"), ["session s1 setup: instructions=54 tools=-1 (-1) outputFormat=-1 took 0.0s"])
    }

    func test_requestEnded_withNoInstructionsSendsAnEmptyMeasurementOnce() {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [prompt(), response()])

        requestEnded(sut, "s1", session)
        requestEnded(sut, "s1", session)

        wait(reports, for: 1)
        XCTAssertEqual(reports.measured, [.init(session: "s1")])
        XCTAssertEqual(model.countsAsked.count, 0)
        expectNoMore(reports, than: 1)
    }

    func test_requestEnded_looksForTheOutputFormatUntilAStructuredPromptComes() {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 0), prompt(), response()])
        requestEnded(sut, "s1", session)
        wait(reports, for: 1)

        session.transcript = Transcript(entries: [instructions(tools: 0), prompt(), response(), structuredPrompt(), response()])
        requestEnded(sut, "s1", session)

        wait(reports, for: 2)
        XCTAssertEqual(reports.measured, [.init(session: "s1", instructions: 54), .init(session: "s1", outputFormat: 167)])
    }

    func test_requestEnded_readsNoMoreOnceEverythingIsMeasured() {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 1), structuredPrompt(), response()])
        requestEnded(sut, "s1", session)
        wait(reports, for: 1)

        requestEnded(sut, "s1", session)
        queue.sync {}
        transcriptQueue.sync {}
        queue.sync {}

        XCTAssertEqual(session.transcriptReadQueues.count, 1)
        XCTAssertEqual(model.countsAsked.count, 4)
    }

    func test_requestEnded_readsTheTranscriptOnItsQueue() {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()

        requestEnded(sut, "s1", session)

        wait(reports, for: 1)
        XCTAssertEqual(session.transcriptReadQueues, ["SetupMeterTests.transcript"])
    }

    func test_requestEnded_logsATranscriptReadOver250ms() {
        let clock = TestClock()
        let (sut, reports, log) = makeSUT(clock: clock)
        let session = FakeSession()
        session.whileReadingTranscript = { clock.advance(by: 0.3) }
        let quick = FakeSession()
        quick.whileReadingTranscript = { clock.advance(by: 0.25) }

        requestEnded(sut, "s1", session)
        requestEnded(sut, "s2", quick)

        wait(reports, for: 2)
        XCTAssertEqual(log.lines(containing: "transcript read"), ["session s1 transcript read took 300 ms"])
    }

    func test_requestEnded_leavesOutAPartWhoseCountFailedAndLogsIt() {
        let (sut, reports, log) = makeSUT(failing: [.toolsCounted, .formatCounted])
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 2), structuredPrompt(), response()])

        requestEnded(sut, "s1", session)

        wait(reports, for: 1)
        XCTAssertEqual(reports.measured, [.init(session: "s1", instructions: 54, toolCount: 2)])
        XCTAssertEqual(
            log.errors, ["tokenCount(instructions + tools) failed: \(CountFailed())", "tokenCount(prompt + format) failed: \(CountFailed())"])
    }

    func test_requestEnded_sendsNothingForALookWhoseInstructionsCountFailed() {
        let (sut, reports, log) = makeSUT(failing: [.instructionsCounted])
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 0), structuredPrompt(), response()])

        requestEnded(sut, "s1", session)

        let logged = eventually { !log.errors.isEmpty }
        XCTAssertTrue(logged)
        XCTAssertEqual(log.errors, ["tokenCount(instructions) failed: \(CountFailed())"])
        expectNoMore(reports, than: 0)
    }

    func test_requestEnded_looksForTheOutputFormatAgainAfterALookWhoseInstructionsCountFailed() {
        let (sut, reports, log) = makeSUT(failing: [.instructionsCounted])
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 0), structuredPrompt(), response()])
        requestEnded(sut, "s1", session)
        let logged = eventually { !log.errors.isEmpty }
        XCTAssertTrue(logged)

        session.transcript = Transcript(entries: [instructions(tools: 0), structuredPrompt(), response(), prompt(), response()])
        requestEnded(sut, "s1", session)

        wait(reports, for: 1)
        XCTAssertEqual(reports.measured, [.init(session: "s1", outputFormat: 167)])
    }

    func test_requestEnded_countsOneAtATimeAcrossSessions() {
        let (sut, reports, _) = makeSUT()
        let first = FakeSession()
        let second = FakeSession()
        first.transcript = Transcript(entries: [instructions(tools: 2), structuredPrompt(), response()])
        second.transcript = first.transcript

        requestEnded(sut, "s1", first)
        requestEnded(sut, "s2", second)

        wait(reports, for: 2)
        XCTAssertEqual(model.mostCountsAtOnce, 1)
    }

    func test_sessionEnded_measuresNothingForASessionEndedBeforeItsTranscriptIsRead() {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 0), prompt(), response()])
        transcriptQueue.suspend()

        requestEnded(sut, "s1", session)
        queue.sync { sut.sessionEnded("s1") }
        transcriptQueue.resume()

        expectNoMore(reports, than: 0)
        XCTAssertEqual(model.countsAsked.count, 0)
    }

    func test_sessionEnded_stillReportsACountAlreadyAsked() {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 0), prompt(), response()])

        requestEnded(sut, "s1", session)
        queue.sync {}
        transcriptQueue.sync {}
        queue.sync { sut.sessionEnded("s1") }

        wait(reports, for: 1)
        XCTAssertEqual(reports.measured, [.init(session: "s1", instructions: 54)])
    }

    func test_requestEnded_reportsAndLogsOnTheQueue() {
        let (sut, reports, log) = makeSUT()
        let session = FakeSession()
        session.transcript = Transcript(entries: [instructions(tools: 1), structuredPrompt(), response()])

        requestEnded(sut, "s1", session)

        wait(reports, for: 1)
        XCTAssertEqual(reports.queues, ["SetupMeterTests"])
        XCTAssertEqual(Set(log.queues), ["SetupMeterTests"])
    }

    // MARK: - Helpers

    private let queue = DispatchQueue(label: "SetupMeterTests")
    private let transcriptQueue = DispatchQueue(label: "SetupMeterTests.transcript")
    private var model = FakeModel()

    private enum Count {
        case instructionsCounted, toolsCounted, formatCounted
    }

    private struct CountFailed: Error {}

    private func makeSUT(
        clock: TestClock = TestClock(), failing: Set<Count> = [], file: StaticString = #filePath, line: UInt = #line
    ) -> (SetupMeter, Reports, LogSpy) {
        model = FakeModel { entries in
            switch entries.first {
            case .instructions(let instructions) where instructions.toolDefinitions.isEmpty:
                if failing.contains(.instructionsCounted) { throw CountFailed() }
                return 54
            case .instructions:
                if failing.contains(.toolsCounted) { throw CountFailed() }
                return 323
            case .prompt(let prompt) where prompt.responseFormat != nil:
                if failing.contains(.formatCounted) { throw CountFailed() }
                return 200
            default:
                return 33
            }
        }
        let reports = Reports()
        let log = LogSpy()
        let start = Date(timeIntervalSince1970: 1_760_178_000)
        let sut = SetupMeter(
            queue: queue, transcriptQueue: transcriptQueue, chain: CountingChain(), model: model, clock: { clock.now(from: start) }, log: log,
            report: reports.report)
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, reports, log)
    }

    private func requestEnded(_ sut: SetupMeter, _ id: String, _ session: FakeSession) {
        queue.sync { sut.requestEnded(id, session: session) }
    }

    private func instructions(tools: Int) -> Transcript.Entry {
        .instructions(
            Transcript.Instructions(
                segments: [.text(.init(content: "Be brief."))],
                toolDefinitions: (0..<tools).map {
                    Transcript.ToolDefinition(name: "tool\($0)", description: "A tool.", parameters: String.generationSchema)
                }
            ))
    }

    private func prompt() -> Transcript.Entry {
        .prompt(Transcript.Prompt(segments: [.text(.init(content: "Hi"))]))
    }

    private func structuredPrompt() -> Transcript.Entry {
        .prompt(Transcript.Prompt(segments: [.text(.init(content: "A recipe"))], responseFormat: Transcript.ResponseFormat(type: String.self)))
    }

    private func response() -> Transcript.Entry {
        .response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: "Hello"))]))
    }

    private final class Reports: Sendable {
        private let state = Mutex<[(measured: ProbeEvent.SetupMeasured, queue: String)]>([])

        var measured: [ProbeEvent.SetupMeasured] { state.withLock { $0.map(\.measured) } }
        var queues: [String] { state.withLock { $0.map(\.queue) } }

        func report(_ measured: ProbeEvent.SetupMeasured) {
            let queue = currentQueueLabel()
            state.withLock { $0.append((measured, queue)) }
        }
    }

    private func wait(_ reports: Reports, for count: Int, file: StaticString = #filePath, line: UInt = #line) {
        let reported = eventually { reports.measured.count >= count }
        XCTAssertTrue(reported, "Expected \(count) reports, got \(reports.measured.count)", file: file, line: line)
    }

    /// Gives the counts a moment, then checks nothing more was reported.
    private func expectNoMore(_ reports: Reports, than count: Int, file: StaticString = #filePath, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 0.1)
        XCTAssertEqual(reports.measured.count, count, file: file, line: line)
    }
}

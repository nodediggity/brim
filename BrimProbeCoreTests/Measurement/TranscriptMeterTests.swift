import BrimProbeCore
import FoundationModels
import Synchronization
import XCTest

@MainActor
final class TranscriptMeterTests: XCTestCase {
    func test_requestEnded_measuresTheTranscriptTheRequestLeft() async {
        let (sut, reports, log) = makeSUT(counts: 185)
        let session = FakeSession()
        session.transcript = transcript(entries: 3)

        requestEnded(sut, "s1", session, "s1-1")

        await countsFinished()
        XCTAssertEqual(reports.measured, [Measured(session: "s1", tokens: 185, entries: 3)])
        XCTAssertEqual(model.countsAsked.map(\.count), [3])
        XCTAssertEqual(session.transcriptReadQueues, ["TranscriptMeterTests.transcript"])
        XCTAssertEqual(log.lines(containing: "tokenCount"), ["s1-1 tokenCount(transcript)=185 entries=3 took 0.0s"])
    }

    func test_requestEnded_measuresAnUnchangedTranscriptOnce() async {
        let (sut, _, log) = makeSUT()
        let session = FakeSession()
        session.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", session, "s1-1")
        await countsFinished()

        requestEnded(sut, "s1", session, "s1-2")
        await countsFinished()

        XCTAssertEqual(model.countsAsked.count, 1)
        XCTAssertEqual(log.debugLines, ["s1-2 transcript queued or unchanged (0 waiting)"])
    }

    func test_requestEnded_measuresATranscriptWithAsManyEntriesButNewOnes() async {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()
        session.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", session, "s1-1")
        await countsFinished()

        session.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", session, "s1-2")

        await countsFinished()
        XCTAssertEqual(reports.measured.count, 2)
        XCTAssertEqual(model.countsAsked.count, 2)
    }

    func test_requestEnded_skipsAMeasurementWhileTheSessionIsRespondingAgain() async {
        let (sut, reports, log) = makeSUT()
        let session = FakeSession()
        session.transcript = transcript(entries: 2)
        session.isResponding = true

        requestEnded(sut, "s1", session, "s1-1")
        await countsFinished()

        XCTAssertEqual(log.lines(containing: "skipped"), ["s1-1 measurement skipped: the session is responding again"])
        XCTAssertEqual(reports.measured, [])
        XCTAssertEqual(model.countsAsked.count, 0)
    }

    func test_requestEnded_logsAFailedCount() async {
        let (sut, _, log) = makeSUT(counting: { throw CountFailed() })
        let session = FakeSession()
        session.transcript = transcript(entries: 2)

        requestEnded(sut, "s1", session, "s1-1")

        await countsFinished()
        XCTAssertEqual(log.errors, ["s1-1 tokenCount failed: \(CountFailed())"])
    }

    func test_requestEnded_triesATranscriptWhoseCountFailedAgainLater() async {
        let failing = Mutex(true)
        let (sut, reports, _) = makeSUT(counting: {
            if failing.withLock({ $0 }) { throw CountFailed() }
            return 185
        })
        let session = FakeSession()
        session.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", session, "s1-1")
        await countsFinished()

        failing.withLock { $0 = false }
        requestEnded(sut, "s1", session, "s1-2")

        await countsFinished()
        XCTAssertEqual(reports.measured, [Measured(session: "s1", tokens: 185, entries: 2)])
    }

    func test_requestEnded_reportsAndLogsOnTheQueue() async {
        let (sut, reports, log) = makeSUT()
        let session = FakeSession()
        session.transcript = transcript(entries: 2)

        requestEnded(sut, "s1", session, "s1-1")

        await countsFinished()
        XCTAssertEqual(reports.queues, ["TranscriptMeterTests"])
        XCTAssertEqual(Set(log.queues), ["TranscriptMeterTests"])
    }

    // MARK: - Helpers

    private let queue = DispatchQueue(label: "TranscriptMeterTests")
    private let transcriptQueue = DispatchQueue(label: "TranscriptMeterTests.transcript")
    private let chain = CountingChain()
    private var model = FakeModel()

    private struct CountFailed: Error {}

    private struct Measured: Equatable {
        let session: String
        let tokens: Int
        let entries: Int
    }

    private func makeSUT(
        counts: Int = 100, counting: (@Sendable () throws -> Int)? = nil, file: StaticString = #filePath, line: UInt = #line
    ) -> (TranscriptMeter, Reports, LogSpy) {
        model = FakeModel { _ in try counting?() ?? counts }
        let reports = Reports()
        let log = LogSpy()
        let clock = TestClock()
        let start = Date(timeIntervalSince1970: 1_760_178_000)
        let sut = TranscriptMeter(
            context: MeterContext(
                queue: queue, transcriptQueue: transcriptQueue, chain: chain, model: model, clock: { clock.now(from: start) }, log: log),
            report: reports.report)
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, reports, log)
    }

    private func requestEnded(_ sut: TranscriptMeter, _ id: String, _ session: FakeSession, _ request: String) {
        queue.sync { sut.requestEnded(id, session: session, request: request) }
        drain()
    }

    /// Lets the transcript read and what it queues finish.
    private func drain() {
        queue.sync {}
        transcriptQueue.sync {}
        queue.sync {}
    }

    private func transcript(entries: Int) -> Transcript {
        Transcript(entries: (0..<entries).map { .prompt(Transcript.Prompt(segments: [.text(.init(content: "Prompt \($0)"))])) })
    }

    /// Lets the counts asked for so far, and what they report on the queue, finish.
    private func countsFinished() async {
        await chain.run {}.value
        queue.sync {}
    }

    private final class Reports: Sendable {
        private let state = Mutex<[(measured: Measured, queue: String)]>([])

        var measured: [Measured] { state.withLock { $0.map(\.measured) } }
        var queues: [String] { state.withLock { $0.map(\.queue) } }

        func report(_ session: String, tokens: Int, entries: Int) {
            let queue = currentQueueLabel()
            state.withLock { $0.append((Measured(session: session, tokens: tokens, entries: entries), queue)) }
        }
    }
}

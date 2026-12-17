import BrimProbeCore
import FoundationModels
import Synchronization
import XCTest

@MainActor
final class TranscriptMeterTests: XCTestCase {
    func test_requestEnded_measuresTheTranscriptTheRequestLeft() {
        let (sut, reports, log) = makeSUT(counts: 185)
        let session = FakeSession()
        session.transcript = transcript(entries: 3)

        requestEnded(sut, "s1", session, "s1-1")

        wait(reports, for: 1)
        XCTAssertEqual(reports.measured, [Measured(session: "s1", tokens: 185, entries: 3)])
        XCTAssertEqual(model.countsAsked.map(\.count), [3])
        XCTAssertEqual(session.transcriptReadQueues, ["TranscriptMeterTests.transcript"])
        XCTAssertEqual(log.lines(containing: "tokenCount"), ["s1-1 tokenCount(transcript)=185 entries=3 took 0.0s"])
    }

    func test_requestEnded_measuresAnUnchangedTranscriptOnce() {
        let (sut, reports, log) = makeSUT()
        let session = FakeSession()
        session.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", session, "s1-1")
        wait(reports, for: 1)

        requestEnded(sut, "s1", session, "s1-2")
        drain()

        XCTAssertEqual(model.countsAsked.count, 1)
        XCTAssertEqual(log.debugLines, ["s1-2 transcript queued or unchanged (0 waiting)"])
    }

    func test_requestEnded_measuresATranscriptWithAsManyEntriesButNewOnes() {
        let (sut, reports, _) = makeSUT()
        let session = FakeSession()
        session.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", session, "s1-1")
        wait(reports, for: 1)

        session.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", session, "s1-2")

        wait(reports, for: 2)
        XCTAssertEqual(model.countsAsked.count, 2)
    }

    func test_requestEnded_measuresOnlyTheNewestTranscriptWaiting() {
        let gate = Gate()
        let (sut, reports, _) = makeSUT(holdingTheChainOn: gate)
        let first = FakeSession()
        let second = FakeSession()
        first.transcript = transcript(entries: 2)
        second.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", first, "s1-1")

        second.transcript = transcript(entries: 2)
        requestEnded(sut, "s2", second, "s2-1")
        second.transcript = transcript(entries: 4)
        requestEnded(sut, "s2", second, "s2-2")
        gate.open()

        wait(reports, for: 2)
        XCTAssertEqual(reports.measured.map(\.entries), [2, 4])
        XCTAssertEqual(model.countsAsked.count, 2)
    }

    func test_requestEnded_skipsAMeasurementWhileTheSessionIsRespondingAgain() {
        let (sut, reports, log) = makeSUT()
        let session = FakeSession()
        session.transcript = transcript(entries: 2)
        session.isResponding = true

        requestEnded(sut, "s1", session, "s1-1")
        drain()

        XCTAssertEqual(log.lines(containing: "skipped"), ["s1-1 measurement skipped: the session is responding again"])
        expectNoMore(reports, than: 0)
        XCTAssertEqual(model.countsAsked.count, 0)
    }

    func test_requestEnded_logsAFailedCount() {
        let (sut, _, log) = makeSUT(counting: { throw CountFailed() })
        let session = FakeSession()
        session.transcript = transcript(entries: 2)

        requestEnded(sut, "s1", session, "s1-1")

        let logged = eventually { !log.errors.isEmpty }
        XCTAssertTrue(logged)
        XCTAssertEqual(log.errors, ["s1-1 tokenCount failed: \(CountFailed())"])
    }

    func test_requestEnded_triesATranscriptWhoseCountFailedAgainLater() {
        let failing = Mutex(true)
        let (sut, reports, log) = makeSUT(counting: {
            if failing.withLock({ $0 }) { throw CountFailed() }
            return 185
        })
        let session = FakeSession()
        session.transcript = transcript(entries: 2)
        requestEnded(sut, "s1", session, "s1-1")
        let failed = eventually { !log.errors.isEmpty }
        XCTAssertTrue(failed)

        failing.withLock { $0 = false }
        requestEnded(sut, "s1", session, "s1-2")

        wait(reports, for: 1)
        XCTAssertEqual(reports.measured, [Measured(session: "s1", tokens: 185, entries: 2)])
    }

    func test_sessionEnded_stillMeasuresWhatWasWaiting() {
        let gate = Gate()
        let (sut, reports, _) = makeSUT(holdingTheChainOn: gate)
        let first = FakeSession()
        let second = FakeSession()
        first.transcript = transcript(entries: 2)
        second.transcript = transcript(entries: 3)
        requestEnded(sut, "s1", first, "s1-1")
        requestEnded(sut, "s2", second, "s2-1")

        queue.sync {
            sut.sessionEnded("s1")
            sut.sessionEnded("s2")
        }
        gate.open()

        wait(reports, for: 2)
        XCTAssertEqual(reports.measured.map(\.session), ["s1", "s2"])
    }

    func test_requestEnded_measuresOneTranscriptAtATime() {
        let (sut, reports, _) = makeSUT()
        let sessions = (1...3).map { _ in FakeSession() }

        for (number, session) in sessions.enumerated() {
            session.transcript = transcript(entries: 2)
            requestEnded(sut, "s\(number)", session, "s\(number)-1")
        }

        wait(reports, for: 3)
        XCTAssertEqual(model.mostCountsAtOnce, 1)
    }

    func test_requestEnded_reportsAndLogsOnTheQueue() {
        let (sut, reports, log) = makeSUT()
        let session = FakeSession()
        session.transcript = transcript(entries: 2)

        requestEnded(sut, "s1", session, "s1-1")

        wait(reports, for: 1)
        XCTAssertEqual(reports.queues, ["TranscriptMeterTests"])
        XCTAssertEqual(Set(log.queues), ["TranscriptMeterTests"])
    }

    // MARK: - Helpers

    private let queue = DispatchQueue(label: "TranscriptMeterTests")
    private let transcriptQueue = DispatchQueue(label: "TranscriptMeterTests.transcript")
    private var model = FakeModel()

    private struct CountFailed: Error {}

    private struct Measured: Equatable {
        let session: String
        let tokens: Int
        let entries: Int
    }

    private func makeSUT(
        counts: Int = 100, counting: (@Sendable () throws -> Int)? = nil, holdingTheChainOn gate: Gate? = nil, file: StaticString = #filePath,
        line: UInt = #line
    ) -> (TranscriptMeter, Reports, LogSpy) {
        model = FakeModel { _ in try counting?() ?? counts }
        let chain = CountingChain()
        if let gate { chain.run { await gate.wait() } }
        let reports = Reports()
        let log = LogSpy()
        let clock = TestClock()
        let start = Date(timeIntervalSince1970: 1_760_178_000)
        let sut = TranscriptMeter(
            queue: queue, transcriptQueue: transcriptQueue, chain: chain, model: model, clock: { clock.now(from: start) }, log: log,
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

    private func wait(_ reports: Reports, for count: Int, file: StaticString = #filePath, line: UInt = #line) {
        let reported = eventually { reports.measured.count >= count }
        XCTAssertTrue(reported, "Expected \(count) reports, got \(reports.measured.count)", file: file, line: line)
    }

    /// Gives the counts a moment, then checks nothing more was reported.
    private func expectNoMore(_ reports: Reports, than count: Int, file: StaticString = #filePath, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 0.1)
        XCTAssertEqual(reports.measured.count, count, file: file, line: line)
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

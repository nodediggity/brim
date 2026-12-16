import BrimProbeCore
import FoundationModels
import Synchronization
import XCTest

@MainActor
final class ToolLoopMeterTests: XCTestCase {
    func test_count_reportsWhatTheSessionHoldsAsCountedWithTheFinalResponsesAsTheOutputOnTheQueue() throws {
        let model = FakeModel(counts: { $0.count * 100 })
        let (sut, log) = makeSUT(model: model)

        let reported = count(sut, [prompt(), toolCalls(), toolOutput(), response()])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 300, cached: 0, output: 100, total: 400, exactness: .counted))
        XCTAssertEqual(reported.queue, "ToolLoopMeterTests")
        XCTAssertEqual(model.countsAsked.map(\.count), [4, 3])
        XCTAssertEqual(log.lines(containing: "tool loop"), ["r1 tool loop counted: input=300 output=100 total=400 (sum input=1227 output=72)"])
    }

    func test_count_keepsWhatACountAddsOfItsOwnInTheInput() throws {
        let (sut, _) = makeSUT(model: FakeModel(counts: { $0.count * 100 + 7 }))

        let reported = count(sut, [prompt(), toolCalls(), toolOutput(), response()])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 307, cached: 0, output: 100, total: 407, exactness: .counted))
    }

    func test_count_countsNoFinalResponseAsNoOutput() throws {
        let model = FakeModel(counts: { $0.count * 100 })
        let (sut, _) = makeSUT(model: model)

        let reported = count(sut, [prompt(), toolCalls(), toolOutput()])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 300, cached: 0, output: 0, total: 300, exactness: .counted))
        XCTAssertEqual(model.countsAsked.map(\.count), [3])
    }

    func test_count_reportsNothingWhereACountFails() {
        struct Failure: Error {}
        let model = FakeModel(counts: { entries in
            guard entries.count > 1 else { throw Failure() }
            return 400
        })
        let (sut, log) = makeSUT(model: model)

        let reported = count(sut, [prompt(), response()], expectingAReport: false)

        XCTAssertNil(reported.usage)
        XCTAssertEqual(log.errors, ["r1 tool loop count failed: Failure(); the sum stays, estimated"])
    }

    func test_count_skipsTheCountWhereTheSessionIsRespondingAgain() {
        let model = FakeModel()
        let (sut, log) = makeSUT(model: model)
        let session = FakeSession()
        session.isResponding = true

        let reported = count(sut, [prompt(), response()], session: session, expectingAReport: false)

        XCTAssertNil(reported.usage)
        XCTAssertEqual(model.countsAsked.count, 0)
        XCTAssertEqual(log.lines(containing: "tool loop"), ["r1 tool loop count skipped: the session is responding again; the sum stays, estimated"])
    }

    func test_count_countsOnTheChainOneAtATime() throws {
        let model = FakeModel()
        let (sut, _) = makeSUT(model: model)
        let reports = Mutex(0)
        let entries = try XCTUnwrap(TranscriptRequest.at(0, in: Transcript(entries: [prompt(), response()])))
        let session = FakeSession()

        for request in ["r1", "r2"] {
            sut.count(request, of: entries, session: session, summed: summed) { _ in reports.withLock { $0 += 1 } }
        }

        XCTAssertTrue(eventually { reports.withLock { $0 } == 2 })
        XCTAssertEqual(model.mostCountsAtOnce, 1)
    }

    // MARK: - Helpers

    private let queue = DispatchQueue(label: "ToolLoopMeterTests")
    private let chain = CountingChain()
    private let summed = ProbeEvent.Usage(input: 1_227, cached: 0, output: 72, total: 1_299, exactness: .exact)

    private func makeSUT(model: FakeModel) -> (ToolLoopMeter, LogSpy) {
        let log = LogSpy()
        let sut = ToolLoopMeter(queue: queue, chain: chain, model: model, log: log)
        trackForMemoryLeaks(sut)
        return (sut, log)
    }

    /// Counts the request `entries` make up, waiting for its report, or with none expected, for the chain and the queue.
    private func count(
        _ sut: ToolLoopMeter, _ entries: [Transcript.Entry], session: FakeSession = FakeSession(), expectingAReport: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) -> (usage: ProbeEvent.Usage?, queue: String?) {
        let reported = Mutex<(usage: ProbeEvent.Usage?, queue: String?)>((nil, nil))
        guard let request = TranscriptRequest.at(0, in: Transcript(entries: entries)) else {
            XCTFail("Expected a request", file: file, line: line)
            return (nil, nil)
        }
        sut.count("r1", of: request, session: session, summed: summed) { usage in
            reported.withLock { $0 = (usage, currentQueueLabel()) }
        }
        if expectingAReport {
            XCTAssertTrue(eventually { reported.withLock { $0.usage != nil } }, "Expected a report", file: file, line: line)
        } else {
            let finished = Mutex(false)
            chain.run { finished.withLock { $0 = true } }
            XCTAssertTrue(eventually { finished.withLock { $0 } }, file: file, line: line)
            queue.sync {}
        }
        return reported.withLock { $0 }
    }

    private func prompt() -> Transcript.Entry {
        .prompt(Transcript.Prompt(segments: [.text(.init(content: "Weather?"))]))
    }

    private func response() -> Transcript.Entry {
        .response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: "Sunny."))]))
    }

    private func toolCalls() -> Transcript.Entry {
        .toolCalls(Transcript.ToolCalls([Transcript.ToolCall(id: "c1", toolName: "weather", arguments: GeneratedContent("Paris"))]))
    }

    private func toolOutput() -> Transcript.Entry {
        .toolOutput(Transcript.ToolOutput(id: "c1", toolName: "weather", segments: [.text(.init(content: "Sunny"))]))
    }
}

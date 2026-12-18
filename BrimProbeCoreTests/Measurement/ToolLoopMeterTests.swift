import BrimProbeCore
import FoundationModels
import Synchronization
import XCTest

@MainActor
final class ToolLoopMeterTests: XCTestCase {
    func test_count_reportsWhatTheSessionHoldsAsCountedWithTheFinalResponsesAsTheOutputOnTheQueue() async throws {
        let model = FakeModel(counts: { $0.count * 100 })
        let (sut, log) = makeSUT(model: model)

        let reported = await count(sut, [prompt(), toolCalls(), toolOutput(), response()])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 300, cached: 0, output: 100, total: 400, exactness: .counted))
        XCTAssertEqual(reported.queue, "ToolLoopMeterTests")
        XCTAssertEqual(model.countsAsked.map(\.count), [4, 3])
        XCTAssertEqual(log.lines(containing: "tool loop"), ["r1 tool loop counted: input=300 output=100 total=400 (sum input=1227 output=72)"])
    }

    func test_count_keepsWhatACountAddsOfItsOwnInTheInput() async throws {
        let (sut, _) = makeSUT(model: FakeModel(counts: { $0.count * 100 + 7 }))

        let reported = await count(sut, [prompt(), toolCalls(), toolOutput(), response()])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 307, cached: 0, output: 100, total: 407, exactness: .counted))
    }

    func test_count_countsNoFinalResponseAsNoOutput() async throws {
        let model = FakeModel(counts: { $0.count * 100 })
        let (sut, _) = makeSUT(model: model)

        let reported = await count(sut, [prompt(), toolCalls(), toolOutput()])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 300, cached: 0, output: 0, total: 300, exactness: .counted))
        XCTAssertEqual(model.countsAsked.map(\.count), [3])
    }

    func test_count_reportsNothingWhereACountFails() async {
        struct Failure: Error {}
        let model = FakeModel(counts: { entries in
            guard entries.count > 1 else { throw Failure() }
            return 400
        })
        let (sut, log) = makeSUT(model: model)

        let reported = await count(sut, [prompt(), response()])

        XCTAssertNil(reported.usage)
        XCTAssertEqual(log.errors, ["r1 tool loop count failed: Failure(); the sum stays, estimated"])
    }

    func test_count_skipsTheCountWhereTheSessionIsRespondingAgain() async {
        let model = FakeModel()
        let (sut, log) = makeSUT(model: model)
        let session = FakeSession()
        session.isResponding = true

        let reported = await count(sut, [prompt(), response()], session: session)

        XCTAssertNil(reported.usage)
        XCTAssertEqual(model.countsAsked.count, 0)
        XCTAssertEqual(log.lines(containing: "tool loop"), ["r1 tool loop count skipped: the session is responding again; the sum stays, estimated"])
    }

    // MARK: - Helpers

    private let queue = DispatchQueue(label: "ToolLoopMeterTests")
    private let chain = CountingChain()
    private let summed = ProbeEvent.Usage(input: 1_227, cached: 0, output: 72, total: 1_299, exactness: .exact)

    private func makeSUT(model: FakeModel, file: StaticString = #filePath, line: UInt = #line) -> (ToolLoopMeter, LogSpy) {
        let log = LogSpy()
        let sut = ToolLoopMeter(
            context: MeterContext(queue: queue, transcriptQueue: queue, chain: chain, model: model, clock: Date.init, log: log))
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, log)
    }

    /// Counts the request `entries` make up, waiting for the count and what it reports on the queue.
    private func count(
        _ sut: ToolLoopMeter, _ entries: [Transcript.Entry], session: FakeSession = FakeSession(), file: StaticString = #filePath,
        line: UInt = #line
    ) async -> (usage: ProbeEvent.Usage?, queue: String?) {
        let reported = Mutex<(usage: ProbeEvent.Usage?, queue: String?)>((nil, nil))
        guard let request = TranscriptRequest.at(0, in: Transcript(entries: entries)) else {
            XCTFail("Expected a request", file: file, line: line)
            return (nil, nil)
        }
        sut.count("r1", of: request, session: session, summed: summed) { usage in
            reported.withLock { $0 = (usage, currentQueueLabel()) }
        }
        await chain.run {}.value
        queue.sync {}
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

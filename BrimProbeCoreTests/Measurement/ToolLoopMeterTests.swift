import BrimProbeCore
import FoundationModels
import Synchronization
import XCTest

@MainActor
final class ToolLoopMeterTests: XCTestCase {
    func test_count_reportsWhatTheSessionHoldsAndTheFinalResponseAsCountedOnTheQueue() throws {
        let model = FakeModel(counts: { $0.count * 100 })
        let (sut, log) = makeSUT(model: model)
        let held = [prompt(), toolCalls(), toolOutput(), response()]

        let reported = count(sut, held: held, finalResponses: [response()])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 300, cached: 0, output: 100, total: 400, exactness: .counted))
        XCTAssertEqual(reported.queue, "ToolLoopMeterTests")
        XCTAssertEqual(model.countsAsked.map(\.count), [4, 1])
        XCTAssertEqual(log.lines(containing: "tool loop"), ["r1 tool loop counted: input=300 output=100 total=400 (sum input=1227 output=72)"])
    }

    func test_count_countsNoFinalResponseAsNoOutput() throws {
        let model = FakeModel(counts: { $0.count * 100 })
        let (sut, _) = makeSUT(model: model)

        let reported = count(sut, held: [prompt(), toolCalls(), toolOutput()], finalResponses: [])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 300, cached: 0, output: 0, total: 300, exactness: .counted))
        XCTAssertEqual(model.countsAsked.map(\.count), [3])
    }

    func test_count_reportsTheSumAsEstimatedWhereACountFails() throws {
        struct Failure: Error {}
        let model = FakeModel(counts: { entries in
            guard entries.count > 1 else { throw Failure() }
            return 400
        })
        let (sut, log) = makeSUT(model: model)

        let reported = count(sut, held: [prompt(), response()], finalResponses: [response()])

        XCTAssertEqual(try XCTUnwrap(reported.usage), .init(input: 1_227, cached: 0, output: 72, total: 1_299, exactness: .estimated))
        XCTAssertEqual(log.errors, ["r1 tool loop count failed: Failure(); sending the sum as estimated"])
    }

    func test_count_countsOnTheChainOneAtATime() {
        let model = FakeModel()
        let (sut, _) = makeSUT(model: model)
        let reports = Mutex(0)

        for request in ["r1", "r2"] {
            sut.count(request, held: [prompt()], finalResponses: [response()], summed: summed) { _ in reports.withLock { $0 += 1 } }
        }

        XCTAssertTrue(eventually { reports.withLock { $0 } == 2 })
        XCTAssertEqual(model.mostCountsAtOnce, 1)
    }

    // MARK: - Helpers

    private let queue = DispatchQueue(label: "ToolLoopMeterTests")
    private let summed = ProbeEvent.Usage(input: 1_227, cached: 0, output: 72, total: 1_299, exactness: .exact)

    private func makeSUT(model: FakeModel) -> (ToolLoopMeter, LogSpy) {
        let log = LogSpy()
        let sut = ToolLoopMeter(queue: queue, chain: CountingChain(), model: model, log: log)
        trackForMemoryLeaks(sut)
        return (sut, log)
    }

    private func count(
        _ sut: ToolLoopMeter, held: [Transcript.Entry], finalResponses: [Transcript.Entry], file: StaticString = #filePath, line: UInt = #line
    ) -> (usage: ProbeEvent.Usage?, queue: String?) {
        let reported = Mutex<(usage: ProbeEvent.Usage?, queue: String?)>((nil, nil))
        sut.count("r1", held: held, finalResponses: finalResponses, summed: summed) { usage in
            reported.withLock { $0 = (usage, currentQueueLabel()) }
        }
        XCTAssertTrue(eventually { reported.withLock { $0.usage != nil } }, "Expected a report", file: file, line: line)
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

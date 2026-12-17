import BrimProbeCore
import FoundationModels
import XCTest

final class TranscriptRequestTests: XCTestCase {
    func test_at_findsTheRequestFromItsPromptToTheNextAndWhatsHeldOnceItEnded() throws {
        let entries = [instructions(), prompt("First"), response("One"), prompt("Second"), response("Two"), prompt("Third")]

        let sut = try XCTUnwrap(TranscriptRequest.at(2, in: Transcript(entries: entries)))

        XCTAssertEqual(sut.entries.map(\.id), entries[3..<5].map(\.id))
        XCTAssertEqual(sut.held.map(\.id), entries[0..<5].map(\.id))
        XCTAssertEqual(sut.next, 5)
    }

    func test_at_runsToTheTranscriptsEndWithoutANextPrompt() throws {
        let entries = [prompt("Only"), response("One")]

        let sut = try XCTUnwrap(TranscriptRequest.at(0, in: Transcript(entries: entries)))

        XCTAssertEqual(sut.entries.map(\.id), entries.map(\.id))
        XCTAssertEqual(sut.next, 2)
    }

    func test_at_findsNothingWithoutAPromptAtOrAfterThePosition() {
        let transcript = Transcript(entries: [instructions(), prompt("Hi"), response("Hello")])

        XCTAssertNil(TranscriptRequest.at(2, in: transcript))
        XCTAssertNil(TranscriptRequest.at(7, in: transcript))
    }

    func test_callsATool_whenItsEntriesHoldAToolCall() throws {
        let looped = Transcript(entries: [prompt("Weather?"), toolCalls(), response("Sunny."), prompt("Next"), toolOutput()])
        let plain = Transcript(entries: [prompt("Hi"), response("Hello"), prompt("Next"), toolCalls()])

        XCTAssertEqual(try XCTUnwrap(TranscriptRequest.at(0, in: looped)).callsATool, true)
        XCTAssertEqual(try XCTUnwrap(TranscriptRequest.at(0, in: plain)).callsATool, false)
    }

    func test_finalResponses_areTheResponsesAfterItsLastToolOutput() throws {
        let entries = [prompt("Weather?"), response("Let me check."), toolCalls(), toolOutput(), response("Sunny."), response("Enjoy.")]

        let sut = try XCTUnwrap(TranscriptRequest.at(0, in: Transcript(entries: entries)))

        XCTAssertEqual(sut.finalResponses.map(\.id), entries[4...].map(\.id))
    }

    func test_finalResponses_areAllItsResponsesWithoutATool() throws {
        let entries = [prompt("Hi"), response("Hello"), response("There")]

        let sut = try XCTUnwrap(TranscriptRequest.at(0, in: Transcript(entries: entries)))

        XCTAssertEqual(sut.finalResponses.map(\.id), entries[1...].map(\.id))
    }

    func test_heldBeforeFinalResponses_isWhatItHeldWithoutTheResponsesAfterItsLastToolOutput() throws {
        let entries = [
            instructions(), prompt("Weather?"), response("Let me check."), toolCalls(), toolOutput(), response("Sunny."), response("Enjoy."),
            prompt("Next"),
        ]

        let sut = try XCTUnwrap(TranscriptRequest.at(1, in: Transcript(entries: entries)))

        XCTAssertEqual(sut.heldBeforeFinalResponses.map(\.id), entries[0..<5].map(\.id))
    }

    func test_heldBeforeFinalResponses_leavesOutAllItsResponsesWithoutATool() throws {
        let entries = [prompt("First"), response("One"), prompt("Second"), response("Two")]

        let sut = try XCTUnwrap(TranscriptRequest.at(1, in: Transcript(entries: entries)))

        XCTAssertEqual(sut.heldBeforeFinalResponses.map(\.id), entries[0..<3].map(\.id))
    }

    func test_at_findsNothingBeforeTheTranscriptsStart() {
        XCTAssertNil(TranscriptRequest.at(-1, in: Transcript(entries: [prompt("Hi")])))
    }

    func test_isAnswered_whenItsEntriesHoldAResponse() throws {
        let transcript = Transcript(entries: [prompt("Weather?"), toolCalls(), toolOutput(), response("Sunny."), prompt("Next"), toolCalls()])

        XCTAssertEqual(try XCTUnwrap(TranscriptRequest.at(0, in: transcript)).isAnswered, true)
        XCTAssertEqual(try XCTUnwrap(TranscriptRequest.at(1, in: transcript)).isAnswered, false)
    }

    // MARK: - Helpers

    private func instructions() -> Transcript.Entry {
        .instructions(Transcript.Instructions(segments: [.text(.init(content: "Be brief."))], toolDefinitions: []))
    }

    private func prompt(_ text: String) -> Transcript.Entry {
        .prompt(Transcript.Prompt(segments: [.text(.init(content: text))]))
    }

    private func response(_ text: String) -> Transcript.Entry {
        .response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: text))]))
    }

    private func toolCalls() -> Transcript.Entry {
        .toolCalls(Transcript.ToolCalls([Transcript.ToolCall(id: "c1", toolName: "weather", arguments: GeneratedContent("Paris"))]))
    }

    private func toolOutput() -> Transcript.Entry {
        .toolOutput(Transcript.ToolOutput(id: "c1", toolName: "weather", segments: [.text(.init(content: "Sunny"))]))
    }
}

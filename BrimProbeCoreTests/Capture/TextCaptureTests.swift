import BrimProbeCore
import FoundationModels
import XCTest

final class TextCaptureTests: XCTestCase {
    func test_text_isTheRequestsPromptAndResponse() {
        let transcript = Transcript(entries: [instructions("Be brief."), prompt("Hi"), response("Hello")])

        XCTAssertEqual(text(of: transcript), ProbeEvent.Text(prompt: "Hi", response: "Hello", truncated: false))
    }

    func test_text_joinsTheResponsesAndLeavesOutToolCallsToolOutputAndReasoning() {
        let transcript = Transcript(entries: [
            prompt("Weather?"),
            .toolCalls(Transcript.ToolCalls([Transcript.ToolCall(id: "c1", toolName: "weather", arguments: GeneratedContent("Paris"))])),
            .toolOutput(Transcript.ToolOutput(id: "c1", toolName: "weather", segments: [.text(.init(content: "Sunny"))])),
            .reasoning(Transcript.Reasoning(segments: [.text(.init(content: "Thinking"))])),
            response("It's sunny."),
            response("Enjoy."),
        ])

        let captured = text(of: transcript)

        XCTAssertEqual(captured, ProbeEvent.Text(prompt: "Weather?", response: "It's sunny.\nEnjoy.", truncated: false))
    }

    func test_text_joinsTextSegmentsAndWritesAStructuredOneAsJSON() {
        let structured = GeneratedContent(properties: ["city": "Paris"])
        let transcript = Transcript(entries: [
            .prompt(Transcript.Prompt(segments: [.text(.init(content: "Plan")), .text(.init(content: "a trip"))])),
            .response(Transcript.Response(assetIDs: [], segments: [.structure(.init(schemaName: "Trip", content: structured))])),
        ])

        let captured = text(of: transcript)

        XCTAssertEqual(captured?.prompt, "Plan\na trip")
        XCTAssertEqual(captured?.response, structured.jsonString)
    }

    func test_text_cutsEachFieldTo4096CharactersAndSaysSo() {
        let long = String(repeating: "é", count: 4_097)
        let exact = String(repeating: "a", count: 4_096)

        let cut = text(of: Transcript(entries: [prompt(long), response("Short")]))
        let kept = text(of: Transcript(entries: [prompt(exact), response(exact)]))

        XCTAssertEqual(cut, ProbeEvent.Text(prompt: String(repeating: "é", count: 4_096), response: "Short", truncated: true))
        XCTAssertEqual(kept, ProbeEvent.Text(prompt: exact, response: exact, truncated: false))
    }

    func test_text_leavesEmptyFieldsOutAndIsNoneWhenBothAre() {
        let unanswered = text(of: Transcript(entries: [prompt("Hi")]))
        let unprompted = text(of: Transcript(entries: [prompt(""), response("Hello")]))
        let empty = text(of: Transcript(entries: [prompt(""), response(""), prompt("Next")]))

        XCTAssertEqual(unanswered, ProbeEvent.Text(prompt: "Hi", response: nil, truncated: false))
        XCTAssertEqual(unprompted, ProbeEvent.Text(prompt: nil, response: "Hello", truncated: false))
        XCTAssertNil(empty)
    }

    // MARK: - Helpers

    private func text(of transcript: Transcript) -> ProbeEvent.Text? {
        TranscriptRequest.at(0, in: transcript).flatMap(TextCapture.text(of:))
    }

    private func instructions(_ text: String) -> Transcript.Entry {
        .instructions(Transcript.Instructions(segments: [.text(.init(content: text))], toolDefinitions: []))
    }

    private func prompt(_ text: String) -> Transcript.Entry {
        .prompt(Transcript.Prompt(segments: [.text(.init(content: text))]))
    }

    private func response(_ text: String) -> Transcript.Entry {
        .response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: text))]))
    }
}

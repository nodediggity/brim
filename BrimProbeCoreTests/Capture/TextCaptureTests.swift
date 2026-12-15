import BrimProbeCore
import FoundationModels
import XCTest

final class TextCaptureTests: XCTestCase {
    func test_request_isThePromptAndResponseOfTheFirstRequestAtOrAfterTheStart() {
        let transcript = Transcript(entries: [instructions("Be brief."), prompt("Hi"), response("Hello")])

        let captured = TextCapture.request(in: transcript, from: 0)

        XCTAssertEqual(captured.text, ProbeEvent.Text(prompt: "Hi", response: "Hello", truncated: false))
        XCTAssertEqual(captured.next, 3)
    }

    func test_request_followsEachRequestByPositionEvenOnceTheNextHasStarted() {
        let transcript = Transcript(entries: [prompt("First"), response("One"), prompt("Second"), response("Two"), prompt("Third")])

        let first = TextCapture.request(in: transcript, from: 0)
        let second = TextCapture.request(in: transcript, from: first.next)

        XCTAssertEqual(first.text, ProbeEvent.Text(prompt: "First", response: "One", truncated: false))
        XCTAssertEqual(first.next, 2)
        XCTAssertEqual(second.text, ProbeEvent.Text(prompt: "Second", response: "Two", truncated: false))
        XCTAssertEqual(second.next, 4)
    }

    func test_request_withNoPromptAtOrAfterTheStartIsNoneAndStaysThere() {
        let transcript = Transcript(entries: [instructions("Be brief."), prompt("Hi"), response("Hello")])

        XCTAssertNil(TextCapture.request(in: Transcript(entries: [instructions("Be brief.")]), from: 0).text)
        XCTAssertEqual(TextCapture.request(in: Transcript(entries: [instructions("Be brief.")]), from: 0).next, 0)
        XCTAssertNil(TextCapture.request(in: transcript, from: 3).text)
        XCTAssertEqual(TextCapture.request(in: transcript, from: 3).next, 3)
        XCTAssertEqual(TextCapture.request(in: transcript, from: 7).next, 7)
    }

    func test_request_joinsTheResponsesAndLeavesOutToolCallsToolOutputAndReasoning() {
        let transcript = Transcript(entries: [
            prompt("Weather?"),
            .toolCalls(Transcript.ToolCalls([Transcript.ToolCall(id: "c1", toolName: "weather", arguments: GeneratedContent("Paris"))])),
            .toolOutput(Transcript.ToolOutput(id: "c1", toolName: "weather", segments: [.text(.init(content: "Sunny"))])),
            .reasoning(Transcript.Reasoning(segments: [.text(.init(content: "Thinking"))])),
            response("It's sunny."),
            response("Enjoy."),
        ])

        let captured = TextCapture.request(in: transcript, from: 0)

        XCTAssertEqual(captured.text, ProbeEvent.Text(prompt: "Weather?", response: "It's sunny.\nEnjoy.", truncated: false))
        XCTAssertEqual(captured.next, 6)
    }

    func test_request_joinsTextSegmentsAndWritesAStructuredOneAsJSON() {
        let structured = GeneratedContent(properties: ["city": "Paris"])
        let transcript = Transcript(entries: [
            .prompt(Transcript.Prompt(segments: [.text(.init(content: "Plan")), .text(.init(content: "a trip"))])),
            .response(Transcript.Response(assetIDs: [], segments: [.structure(.init(schemaName: "Trip", content: structured))])),
        ])

        let captured = TextCapture.request(in: transcript, from: 0)

        XCTAssertEqual(captured.text?.prompt, "Plan\na trip")
        XCTAssertEqual(captured.text?.response, structured.jsonString)
    }

    func test_request_cutsEachFieldTo4096CharactersAndSaysSo() {
        let long = String(repeating: "é", count: 4_097)
        let exact = String(repeating: "a", count: 4_096)

        let cut = TextCapture.request(in: Transcript(entries: [prompt(long), response("Short")]), from: 0).text
        let kept = TextCapture.request(in: Transcript(entries: [prompt(exact), response(exact)]), from: 0).text

        XCTAssertEqual(cut, ProbeEvent.Text(prompt: String(repeating: "é", count: 4_096), response: "Short", truncated: true))
        XCTAssertEqual(kept, ProbeEvent.Text(prompt: exact, response: exact, truncated: false))
    }

    func test_request_leavesEmptyFieldsOutAndIsNoneWhenBothAre() {
        let unanswered = TextCapture.request(in: Transcript(entries: [prompt("Hi")]), from: 0)
        let unprompted = TextCapture.request(in: Transcript(entries: [prompt(""), response("Hello")]), from: 0)
        let empty = TextCapture.request(in: Transcript(entries: [prompt(""), response(""), prompt("Next")]), from: 0)

        XCTAssertEqual(unanswered.text, ProbeEvent.Text(prompt: "Hi", response: nil, truncated: false))
        XCTAssertEqual(unprompted.text, ProbeEvent.Text(prompt: nil, response: "Hello", truncated: false))
        XCTAssertEqual(unanswered.next, 1)
        XCTAssertNil(empty.text)
        XCTAssertEqual(empty.next, 2)
    }

    // MARK: - Helpers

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

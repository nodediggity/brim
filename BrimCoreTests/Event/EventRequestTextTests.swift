import BrimCore
import XCTest

final class EventRequestTextTests: XCTestCase {
    func test_capturing_keepsFieldsWithinTheLimitAsTheyAre() {
        let text = Event.RequestText(capturing: fill(Event.RequestText.limit), response: "de")

        XCTAssertEqual(text, Event.RequestText(prompt: fill(Event.RequestText.limit), response: "de"))
    }

    func test_capturing_cutsALongPromptToTheLimitAndMarksItTruncated() {
        let text = Event.RequestText(capturing: fill(Event.RequestText.limit + 1), response: "de")

        XCTAssertEqual(text, Event.RequestText(prompt: fill(Event.RequestText.limit), response: "de", truncated: true))
    }

    func test_capturing_cutsALongResponseToTheLimitAndMarksItTruncated() {
        let text = Event.RequestText(capturing: "ab", response: fill(Event.RequestText.limit + 1))

        XCTAssertEqual(text, Event.RequestText(prompt: "ab", response: fill(Event.RequestText.limit), truncated: true))
    }

    func test_capturing_countsCharactersNotBytesSoAnEmojiIsNeverSplit() {
        let start = fill(Event.RequestText.limit - 2)
        let text = Event.RequestText(capturing: start + "👍🏽👨‍👩‍👧é!", response: nil)

        XCTAssertEqual(text, Event.RequestText(prompt: start + "👍🏽👨‍👩‍👧", truncated: true))
    }

    func test_capturing_omitsAnEmptyOrAbsentField() {
        XCTAssertEqual(Event.RequestText(capturing: "", response: "hi"), Event.RequestText(response: "hi"))
        XCTAssertEqual(Event.RequestText(capturing: "hi", response: nil), Event.RequestText(prompt: "hi"))
    }

    func test_capturing_isNilWhenBothFieldsAreEmptyOrAbsent() {
        XCTAssertNil(Event.RequestText(capturing: "", response: ""))
        XCTAssertNil(Event.RequestText(capturing: nil, response: nil))
    }

    func test_limit_isFourThousandNinetySixCharacters() {
        XCTAssertEqual(Event.RequestText.limit, 4096)
    }

    // MARK: - Helpers

    private func fill(_ count: Int) -> String {
        String(repeating: "a", count: count)
    }
}

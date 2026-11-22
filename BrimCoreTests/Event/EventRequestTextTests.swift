import XCTest
import BrimCore

final class EventRequestTextTests: XCTestCase {
    func test_capturing_keepsFieldsWithinTheLimitAsTheyAre() {
        let text = Event.RequestText(capturing: "abc", response: "de", limit: 3)

        XCTAssertEqual(text, Event.RequestText(prompt: "abc", response: "de"))
        XCTAssertEqual(text?.truncated, false)
    }

    func test_capturing_cutsALongPromptToTheLimitAndMarksItTruncated() {
        let text = Event.RequestText(capturing: "abcdef", response: "de", limit: 3)

        XCTAssertEqual(text, Event.RequestText(prompt: "abc", response: "de", truncated: true))
    }

    func test_capturing_cutsALongResponseToTheLimitAndMarksItTruncated() {
        let text = Event.RequestText(capturing: "ab", response: "defghi", limit: 3)

        XCTAssertEqual(text, Event.RequestText(prompt: "ab", response: "def", truncated: true))
    }

    func test_capturing_countsCharactersNotBytesSoAnEmojiIsNeverSplit() {
        let text = Event.RequestText(capturing: "👍🏽👨‍👩‍👧é!", response: nil, limit: 3)

        XCTAssertEqual(text, Event.RequestText(prompt: "👍🏽👨‍👩‍👧é", truncated: true))
    }

    func test_capturing_omitsAnEmptyOrAbsentField() {
        XCTAssertEqual(Event.RequestText(capturing: "", response: "hi"), Event.RequestText(response: "hi"))
        XCTAssertEqual(Event.RequestText(capturing: "hi", response: nil), Event.RequestText(prompt: "hi"))
    }

    func test_capturing_isNilWhenBothFieldsAreEmptyOrAbsent() {
        XCTAssertNil(Event.RequestText(capturing: "", response: ""))
        XCTAssertNil(Event.RequestText(capturing: nil, response: nil))
    }

    func test_capturing_defaultsToAFourThousandNinetySixCharacterLimit() {
        let atLimit = String(repeating: "a", count: 4096)

        XCTAssertEqual(Event.RequestText.limit, 4096)
        XCTAssertEqual(Event.RequestText(capturing: atLimit, response: nil), Event.RequestText(prompt: atLimit))
        XCTAssertEqual(Event.RequestText(capturing: atLimit + "b", response: nil), Event.RequestText(prompt: atLimit, truncated: true))
    }
}

import BrimCore
import Foundation
import XCTest

final class CapturedTextPresenterTests: XCTestCase {
    func test_map_withCaptureOffSaysSoAndOffersPrivacySettings() {
        XCTAssertEqual(
            map(requests([.init(prompt: "Hi")]), captureText: false),
            .off(
                .init(
                    title: "Text capture is off.",
                    message: "Turn it on in Settings to see prompts and responses here. Everything stays on this Mac.",
                    openSettingsTitle: "Open Privacy Settings")))
    }

    func test_map_withCaptureOnAndNoTextSaysHowToCaptureSome() {
        XCTAssertEqual(
            map(requests([nil, nil]), captureText: true),
            .on(
                .init(
                    session: key, title: "Captured text",
                    emptyText:
                        "Capture is on. Relaunch the app with the probe (the ⋯ menu in Brim's popover) to capture this session's prompts and responses.",
                    rows: [])))
    }

    func test_map_listsEachRequestWithTextInOrderNumberedByItsPlaceInTheSession() {
        let captured = map(
            requests([nil, .init(prompt: "Plan a trip", response: "Here's a plan"), nil, .init(response: "Only an answer")]), captureText: true)

        XCTAssertEqual(
            captured,
            .on(
                .init(
                    session: key, title: "Captured text", emptyText: nil,
                    rows: [
                        .init(
                            number: "#2", preview: "Plan a trip", accessibilityLabel: "Request 2: Plan a trip",
                            passages: [.init(title: "Prompt", text: "Plan a trip"), .init(title: "Response", text: "Here's a plan")], truncation: nil),
                        .init(
                            number: "#4", preview: "Only an answer", accessibilityLabel: "Request 4: Only an answer",
                            passages: [.init(title: "Response", text: "Only an answer")], truncation: nil),
                    ])))
    }

    func test_map_previewsTheTextOnOneLine() {
        guard case .on(let on) = map(requests([.init(prompt: "Plan\na trip\r\nto Rome")]), captureText: true) else {
            return XCTFail("Expected capture on")
        }

        XCTAssertEqual(on.rows.map(\.preview), ["Plan a trip to Rome"])
        XCTAssertEqual(on.rows.first?.passages.first?.text, "Plan\na trip\r\nto Rome")
    }

    func test_map_saysWhenTheProbeCutTheText() {
        guard case .on(let on) = map(requests([.init(prompt: "Long", truncated: true)]), captureText: true) else {
            return XCTFail("Expected capture on")
        }

        XCTAssertEqual(on.rows.first?.truncation, "Cut to 4,096 characters per field.")
    }

    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "Inspector")
    }

    // MARK: - Helpers

    private func map(_ session: Session, captureText: Bool) -> CapturedTextViewModel {
        CapturedTextPresenter.map(session: session, captureText: captureText, locale: Locale(identifier: "en_GB"))
    }

    private let key = Session.Key(pid: 100, session: "100-1")

    private func requests(_ texts: [Event.RequestText?]) -> Session {
        makeMeasuredSession(
            key, tokens: 1_000,
            requests: texts.enumerated().map { index, text in
                let start = Double(10 * (index + 1))
                return Session.Request(id: RequestID(rawValue: "r\(index + 1)"), startedAt: start, completedAt: start + 5, text: text)
            })
    }
}

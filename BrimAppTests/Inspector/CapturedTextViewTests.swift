import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class CapturedTextViewTests: XCTestCase {
    func test_display_withCaptureOffSaysSoOnADashedPanelAndOpenPrivacySettingsAsksForTheSettings() throws {
        let sut = makeSUT()
        var opened = 0
        sut.onOpenSettings = { opened += 1 }

        sut.display(.off(.init(title: "Text capture is off.", message: "Turn it on.", openSettingsTitle: "Open Privacy Settings")))
        try XCTUnwrap(button(titled: "Open Privacy Settings", in: sut)).performClick(nil)

        XCTAssertEqual(shownLabels(in: sut), ["Text capture is off.", "Turn it on."])
        XCTAssertEqual(opened, 1)
        XCTAssertTrue(sut.isDashed)
    }

    func test_display_withCaptureOnAndNoTextSaysHowToCaptureSome() {
        let sut = makeSUT()

        sut.display(.on(.init(session: first, title: "Captured text", emptyText: "Relaunch the app.", rows: [])))

        XCTAssertEqual(shownLabels(in: sut), ["Captured text", "Relaunch the app."])
        XCTAssertFalse(sut.isDashed)
    }

    func test_rows_startCollapsedToTheirNumberAndPreviewAndOpenToTheirPassages() throws {
        let sut = makeSUT()

        sut.display(captured)

        XCTAssertEqual(shownLabels(in: sut), ["Captured text", "#2", "Plan a trip", "#4", "Only an answer"])
        try XCTUnwrap(sut.rows.first).disclosure.performClick(nil)
        XCTAssertEqual(
            shownLabels(in: sut),
            [
                "Captured text", "#2", "Plan a trip", "Prompt", "Plan a trip", "Response", "Here's a plan", "Cut to 4,096 characters per field.",
                "#4", "Only an answer",
            ])
        XCTAssertEqual(sut.rows.first?.disclosure.state, .on)
        try XCTUnwrap(sut.rows.first).disclosure.performClick(nil)
        XCTAssertEqual(shownLabels(in: sut), ["Captured text", "#2", "Plan a trip", "#4", "Only an answer"])
    }

    func test_passages_canBeSelectedAndCopied() {
        let sut = makeSUT()
        sut.display(captured)

        let passages = descendants(of: sut).compactMap { $0 as? NSTextField }.filter { ["Plan a trip", "Here's a plan"].contains($0.stringValue) }

        XCTAssertEqual(passages.filter(\.isSelectable).map(\.stringValue), ["Plan a trip", "Here's a plan"])
    }

    func test_display_ofTheSessionAgainKeepsARowOpen() throws {
        let sut = makeSUT()
        sut.display(captured)
        try XCTUnwrap(sut.rows.last).disclosure.performClick(nil)

        sut.display(captured)

        XCTAssertEqual(sut.rows.map { $0.disclosure.state }, [.off, .on])
    }

    func test_display_ofAnotherSessionStartsItsRowsCollapsedThoughTheirNumbersMatch() throws {
        let sut = makeSUT()
        sut.display(captured)
        try XCTUnwrap(sut.rows.first).disclosure.performClick(nil)

        sut.display(captured(in: second))

        XCTAssertEqual(sut.rows.map { $0.disclosure.state }, [.off, .off])
    }

    func test_display_withCaptureTurnedOffLeavesNoneOfTheTextShownOrHidden() {
        let sut = makeSUT()
        sut.display(captured)

        sut.display(.off(.init(title: "Text capture is off.", message: "Turn it on.", openSettingsTitle: "Open Privacy Settings")))

        XCTAssertEqual(labels(in: sut), ["Text capture is off.", "Turn it on."])
    }

    func test_rows_areReadAsTheirViewModelSays() {
        let sut = makeSUT()

        sut.display(captured)

        XCTAssertEqual(sut.rows.map { $0.disclosure.accessibilityLabel() }, ["Request 2: Plan a trip", "Request 4: Only an answer"])
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> CapturedTextView {
        let sut = CapturedTextView()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private var captured: CapturedTextViewModel { captured(in: first) }

    private func captured(in session: Session.Key) -> CapturedTextViewModel {
        .on(
            .init(
                session: session, title: "Captured text", emptyText: nil,
                rows: [
                    .init(
                        number: "#2", preview: "Plan a trip", accessibilityLabel: "Request 2: Plan a trip",
                        passages: [.init(title: "Prompt", text: "Plan a trip"), .init(title: "Response", text: "Here's a plan")],
                        truncation: "Cut to 4,096 characters per field."),
                    .init(
                        number: "#4", preview: "Only an answer", accessibilityLabel: "Request 4: Only an answer",
                        passages: [.init(title: "Response", text: "Only an answer")], truncation: nil),
                ]))
    }

    private let first = Session.Key(pid: 7, session: "7-1")
    private let second = Session.Key(pid: 7, session: "7-2")

    private func shownLabels(in view: NSView) -> [String] {
        descendants(of: view).compactMap { $0 as? NSTextField }.filter { !$0.isHiddenOrHasHiddenAncestor }.map(\.stringValue)
    }
}

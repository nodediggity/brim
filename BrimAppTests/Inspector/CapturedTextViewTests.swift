import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct CapturedTextViewTests {
    @Test("With capture off, a dashed panel says so and Open Privacy Settings asks for the settings")
    func off() throws {
        let sut = CapturedTextView()
        var opened = 0
        sut.onOpenSettings = { opened += 1 }

        sut.display(.off(.init(title: "Text capture is off.", message: "Turn it on.", openSettingsTitle: "Open Privacy Settings")))
        try #require(button(titled: "Open Privacy Settings", in: sut)).performClick(nil)

        #expect(shownLabels(in: sut) == ["Text capture is off.", "Turn it on."])
        #expect(opened == 1)
        #expect(sut.isDashed)
    }

    @Test("With capture on and no text, the card says how to capture some")
    func empty() {
        let sut = CapturedTextView()

        sut.display(.on(.init(session: first, title: "Captured text", emptyText: "Relaunch the app.", rows: [])))

        #expect(shownLabels(in: sut) == ["Captured text", "Relaunch the app."])
        #expect(!sut.isDashed)
    }

    @Test("Each request's row starts collapsed to its number and preview, and opens to its passages")
    func rows() throws {
        let sut = CapturedTextView()

        sut.display(captured)

        #expect(shownLabels(in: sut) == ["Captured text", "#2", "Plan a trip", "#4", "Only an answer"])
        try #require(sut.rows.first).disclosure.performClick(nil)
        #expect(
            shownLabels(in: sut) == [
                "Captured text", "#2", "Plan a trip", "Prompt", "Plan a trip", "Response", "Here's a plan", "Cut to 4,096 characters per field.",
                "#4", "Only an answer",
            ])
        #expect(sut.rows.first?.disclosure.state == .on)
        try #require(sut.rows.first).disclosure.performClick(nil)
        #expect(shownLabels(in: sut) == ["Captured text", "#2", "Plan a trip", "#4", "Only an answer"])
    }

    @Test("A passage's text can be selected and copied")
    func selectable() throws {
        let sut = CapturedTextView()
        sut.display(captured)

        let passages = descendants(of: sut).compactMap { $0 as? NSTextField }.filter { ["Plan a trip", "Here's a plan"].contains($0.stringValue) }

        #expect(passages.filter(\.isSelectable).map(\.stringValue) == ["Plan a trip", "Here's a plan"])
    }

    @Test("A row stays open as the panel shows the session again")
    func staysOpen() throws {
        let sut = CapturedTextView()
        sut.display(captured)
        try #require(sut.rows.last).disclosure.performClick(nil)

        sut.display(captured)

        #expect(sut.rows.map { $0.disclosure.state } == [.off, .on])
    }

    @Test("Another session's rows start collapsed, though their numbers match")
    func anotherSession() throws {
        let sut = CapturedTextView()
        sut.display(captured)
        try #require(sut.rows.first).disclosure.performClick(nil)

        sut.display(captured(in: second))

        #expect(sut.rows.map { $0.disclosure.state } == [.off, .off])
    }

    @Test("Turning capture off leaves none of the text in the panel, shown or hidden")
    func offKeepsNoText() {
        let sut = CapturedTextView()
        sut.display(captured)

        sut.display(.off(.init(title: "Text capture is off.", message: "Turn it on.", openSettingsTitle: "Open Privacy Settings")))

        #expect(labels(in: sut) == ["Text capture is off.", "Turn it on."])
    }

    @Test("Each row is read as its view model says")
    func accessibility() {
        let sut = CapturedTextView()

        sut.display(captured)

        #expect(sut.rows.map { $0.disclosure.accessibilityLabel() } == ["Request 2: Plan a trip", "Request 4: Only an answer"])
    }

    // MARK: - Helpers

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

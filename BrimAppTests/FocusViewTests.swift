@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct FocusViewTests {
    @Test("VoiceOver reads the fill, the bar, each legend entry, the badges and each request as one element") func accessibility() {
        let focus = FocusSamples.focus(FocusSamples.tripPlanner, name: "Trip planner chat")

        let labels = elements(in: FocusView(focus)).map { $0.accessibilityLabel() ?? "" }

        #expect(labels.contains(focus.session.fill.accessibilityLabel))
        #expect(labels.contains(focus.session.bar.accessibilityLabel))
        #expect(labels.contains(focus.session.fill.badge.accessibilityLabel))
        for entry in focus.session.legend?.entries ?? [] {
            #expect(labels.contains(entry.tokens.accessibilityLabel))
        }
        if case let .turnsLeft(turnsLeft) = focus.outlook {
            #expect(labels.contains(turnsLeft.accessibilityLabel))
        } else {
            Issue.record("Expected the turns-left card, got \(String(describing: focus.outlook))")
        }
        for row in focus.requests?.rows ?? [] {
            #expect(labels.contains(row.accessibilityLabel))
        }
    }

    @Test("The table's cells aren't read one by one, as their row reads them") func tableCells() {
        let focus = FocusSamples.focus(FocusSamples.tripPlanner)

        let labels = elements(in: FocusView(focus)).compactMap { ($0 as? NSTextField)?.stringValue }

        #expect(!labels.contains(focus.requests?.columns.first ?? "?"))
        #expect(!labels.contains(focus.requests?.rows.first?.input ?? "?"))
    }

    @Test("The title, the counts' exactness and the tokens left explain themselves in tooltips") func toolTips() {
        let focus = FocusSamples.focus(FocusSamples.tripPlanner, name: "Trip planner chat")

        let toolTips = Set(descendants(of: FocusView(focus)).compactMap(\.toolTip))

        #expect(toolTips.contains(focus.session.header.titleToolTip))
        #expect(toolTips.contains(focus.session.fill.badge.toolTip))
        #expect(focus.session.fill.tokensLeft.map { toolTips.contains($0.toolTip) } == true)
        #expect(focus.requests?.rows.compactMap(\.toolTip).first.map(toolTips.contains) == true)
    }

    @Test("The overflow card says what was needed, over by how much, and what to do") func overflow() throws {
        let focus = FocusSamples.focus(FocusSamples.overflowed)
        guard case let .overflow(overflow) = focus.outlook else { throw Expectation.failed("Got \(String(describing: focus.outlook))") }

        let texts = descendants(of: FocusView(focus)).compactMap { ($0 as? NSTextField)?.stringValue }

        #expect(texts.contains(overflow.title))
        #expect(overflow.needed.map { texts.contains($0.text.text) } == true)
        #expect(overflow.advice.map { texts.contains($0.text) } == true)
    }

    @Test("The actions menu lists the session's actions and runs the chosen one") func actionsMenu() throws {
        let focus = FocusSamples.focus(FocusSamples.tripPlanner, name: "Trip planner chat")
        let view = FocusView(focus)
        var chosen: [SessionMenuItem.Action] = []
        view.onAction = { chosen.append($0) }
        let button = try #require(descendants(of: view).compactMap { $0 as? SessionActionsButton }.first)

        let menu = button.actionsMenu()
        menu.items.last.map { menu.performActionForItem(at: menu.index(of: $0)) }

        #expect(menu.items.map(\.title) == focus.session.header.actions.map(\.title))
        #expect(chosen == [.clearName])
        #expect(button.accessibilityLabel() == focus.session.header.actionsAccessibilityLabel)
    }

    // MARK: - Helpers

    private enum Expectation: Error { case failed(String) }

    private func elements(in view: NSView) -> [NSView] {
        descendants(of: view).filter { $0.isAccessibilityElement() }
    }
}

import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct FocusViewTests {
    @Test("VoiceOver reads the fill, the bar, each legend entry, the badges and each request as one element") func accessibility() {
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")

        let labels = elements(in: FocusView(focus)).map { $0.accessibilityLabel() ?? "" }

        #expect(labels.contains(focus.session.fill.accessibilityLabel))
        #expect(labels.contains(focus.session.bar.accessibilityLabel))
        #expect(labels.contains(focus.session.fill.badge.accessibilityLabel))
        for entry in focus.session.legend?.entries ?? [] {
            #expect(labels.contains(entry.tokens.accessibilityLabel))
        }
        if case .turnsLeft(let turnsLeft) = focus.outlook {
            #expect(labels.contains(turnsLeft.accessibilityLabel))
        } else {
            Issue.record("Expected the turns-left card, got \(String(describing: focus.outlook))")
        }
        for row in focus.requests?.rows ?? [] {
            #expect(labels.contains(row.accessibilityLabel))
        }
    }

    @Test("The table's cells aren't read one by one, as their row reads them") func tableCells() {
        let focus = PopoverSamples.focus(.tripPlanner)

        let labels = elements(in: FocusView(focus)).compactMap { ($0 as? NSTextField)?.stringValue }

        #expect(!labels.contains(focus.requests?.columns.first ?? "?"))
        #expect(!labels.contains(focus.requests?.rows.first?.input ?? "?"))
    }

    @Test("The title, the counts' exactness and the tokens left explain themselves in tooltips") func toolTips() {
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")

        let toolTips = Set(descendants(of: FocusView(focus)).compactMap(\.toolTip))

        #expect(toolTips.contains(focus.session.header.titleToolTip))
        #expect(toolTips.contains(focus.session.fill.badge.toolTip))
        #expect(focus.session.fill.tokensLeft.map { toolTips.contains($0.toolTip) } == true)
        #expect(focus.requests?.rows.compactMap(\.toolTip).first.map(toolTips.contains) == true)
    }

    @Test("The overflow card says what was needed, over by how much, and what to do") func overflow() throws {
        let focus = PopoverSamples.focus(.overflowed)
        guard case .overflow(let overflow) = focus.outlook else { throw Expectation.failed("Got \(String(describing: focus.outlook))") }

        let texts = descendants(of: FocusView(focus)).compactMap { ($0 as? NSTextField)?.stringValue }

        #expect(texts.contains(overflow.title))
        #expect(overflow.needed.map { texts.contains($0.text.text) } == true)
        #expect(overflow.advice.map { texts.contains($0.text) } == true)
    }

    @Test("The actions menu lists the session's actions and runs the chosen one") func actionsMenu() throws {
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")
        let view = FocusView(focus)
        var chosen: [SessionMenuItem.Action] = []
        view.onAction = { chosen.append($0) }
        let button = try #require(descendants(of: view).compactMap { $0 as? SessionActionsButton }.first)

        let menu = button.actionsMenu()
        menu.performActionForItem(at: try #require(menu.items.firstIndex { $0.title == "Clear Name" }))

        #expect(menu.items.filter { !$0.isSeparatorItem }.map(\.title) == focus.session.header.actions.map(\.title))
        #expect(chosen == [.clearName])
        #expect(button.accessibilityLabel() == focus.session.header.actionsAccessibilityLabel)
    }

    @Test("The actions menu puts Relaunch with Probe after a divider, disabled when it can't run") func relaunchInTheActionsMenu() throws {
        let view = FocusView(PopoverSamples.focus(.tripPlanner))
        let button = try #require(descendants(of: view).compactMap { $0 as? SessionActionsButton }.first)

        let menu = button.actionsMenu()

        #expect(!menu.autoenablesItems)
        #expect(menu.items.map(\.isSeparatorItem) == [false, true, false])
        #expect(menu.items.last?.title == "Relaunch SignalSample with Probe")
        #expect(menu.items.last?.isEnabled == false)
        #expect(menu.items.first?.isEnabled == true)
    }

    @Test("The title has its own line under the app name, both whole at the popover's width, and the rename field takes that line") func titleLine()
        throws
    {
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")
        let view = laidOut(FocusView(focus), width: 340)
        let texts = descendants(of: view).compactMap { $0 as? NSTextField }
        let appName = try #require(texts.first { $0.stringValue == focus.session.header.appName })
        let title = try #require(texts.first { $0 is SessionTitleLabel })
        let device = try #require(texts.first { $0.stringValue == focus.session.header.deviceLine })

        let renaming = laidOut(FocusView(PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true)), width: 340)
        let field = try #require((renaming as? FocusView)?.renameField)

        #expect(frame(of: title, in: view).minY >= frame(of: appName, in: view).maxY)
        #expect(frame(of: device, in: view).minY >= frame(of: title, in: view).maxY)
        #expect(title.frame.width >= title.intrinsicContentSize.width)
        #expect(appName.frame.width >= appName.intrinsicContentSize.width)
        #expect(field.frame.width >= 150)
    }

    // MARK: - Helpers

    private func laidOut(_ view: NSView, width: CGFloat) -> NSView {
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalToConstant: width).isActive = true
        view.layoutSubtreeIfNeeded()
        view.frame = NSRect(origin: .zero, size: NSSize(width: width, height: ceil(view.fittingSize.height)))
        view.layoutSubtreeIfNeeded()
        return view
    }

    /// The frame from the top, in `root`'s coordinates.
    private func frame(of view: NSView, in root: NSView) -> NSRect {
        let frame = view.convert(view.bounds, to: root)
        return root.isFlipped ? frame : NSRect(x: frame.minX, y: root.bounds.height - frame.maxY, width: frame.width, height: frame.height)
    }

    private enum Expectation: Error { case failed(String) }

    private func elements(in view: NSView) -> [NSView] {
        descendants(of: view).filter { $0.isAccessibilityElement() }
    }
}

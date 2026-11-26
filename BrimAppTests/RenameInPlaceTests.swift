@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct RenameInPlaceTests {
    @Test("Double-clicking the title starts renaming") func doubleClick() throws {
        let view = FocusView(PopoverSamples.focus(.tripPlanner))
        var actions: [SessionMenuItem.Action] = []
        view.onAction = { actions.append($0) }
        let title = try #require(descendants(of: view).compactMap { $0 as? SessionTitleLabel }.first)

        title.mouseDown(with: try click(count: 1))
        #expect(actions.isEmpty)
        title.mouseDown(with: try click(count: 2))

        #expect(actions == [.rename])
    }

    @Test("While renaming the field replaces the title, holding the name with its placeholder") func field() throws {
        let view = FocusView(PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true))

        let field = try #require(view.renameField)

        #expect(field.stringValue == "Trip planner chat")
        #expect(field.placeholderString == "Session name")
        #expect(field.accessibilityLabel() == "Session name")
        #expect(field.isEditable)
        #expect(descendants(of: view).compactMap { $0 as? SessionTitleLabel }.isEmpty)
    }

    @Test("Return commits the name and Escape cancels, neither going further") func returnAndEscape() throws {
        let field = try #require(FocusView(PopoverSamples.focus(.tripPlanner, renaming: true)).renameField)
        var committed: [String] = []
        var cancels = 0
        field.onCommit = { committed.append($0) }
        field.onCancel = { cancels += 1 }
        field.stringValue = "Checkout"

        let returnHandled = field.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:)))
        let escapeHandled = field.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:)))
        let otherHandled = field.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.moveLeft(_:)))

        #expect(committed == ["Checkout"])
        #expect(cancels == 1)
        #expect(returnHandled && escapeHandled && !otherHandled)
    }

    @Test("What's typed survives the screen being redrawn, and goes once renaming ends") func draft() throws {
        let sut = PopoverContentStack()
        let renaming = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true)
        sut.display(.session(back: "All sessions", session: renaming))
        let field = try #require(renameField(in: sut))
        field.stringValue = "Trip to Rome"
        field.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))

        sut.display(.session(back: "All sessions", session: renaming))
        #expect(renameField(in: sut)?.stringValue == "Trip to Rome")

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")))
        sut.display(.session(back: "All sessions", session: renaming))
        #expect(renameField(in: sut)?.stringValue == "Trip planner chat")
    }

    @Test("The caret and the selection survive the screen being redrawn") func selection() throws {
        let (sut, window) = inWindow(PopoverContentStack())
        defer { window.close() }
        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true)))
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.setSelectedRange(NSRange(location: 0, length: 4))

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner", renaming: true)))

        let redrawn = try #require(window.firstResponder as? NSTextView)
        #expect(redrawn.string == "Trip planner chat")
        #expect(redrawn.selectedRange() == NSRange(location: 0, length: 4))
    }

    @Test("Committing or cancelling in the stack reports it and drops the draft") func commitAndCancel() throws {
        let sut = PopoverContentStack()
        var committed: [String] = []
        var cancels = 0
        sut.onCommitRename = { committed.append($0) }
        sut.onCancelRename = { cancels += 1 }
        let renaming = PopoverSamples.focus(.tripPlanner, renaming: true)
        sut.display(.session(back: "All sessions", session: renaming))
        let field = try #require(renameField(in: sut))
        field.stringValue = "Checkout"
        field.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))

        field.onCommit(field.stringValue)
        sut.display(.session(back: "All sessions", session: renaming))
        try #require(renameField(in: sut)).onCancel()

        #expect(committed == ["Checkout"])
        #expect(cancels == 1)
        #expect(renameField(in: sut)?.stringValue == "")
    }

    // MARK: - Helpers

    private func inWindow(_ stack: PopoverContentStack) -> (PopoverContentStack, NSWindow) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = stack
        return (stack, window)
    }

    private func renameField(in stack: PopoverContentStack) -> RenameField? {
        stack.arrangedSubviews.lazy.compactMap { ($0 as? FocusView)?.renameField }.first
    }

    private func click(count: Int) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0,
            clickCount: count, pressure: 1))
    }
}

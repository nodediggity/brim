import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class RenameInPlaceTests: XCTestCase {
    func test_doubleClickOnTheTitle_startsRenaming() throws {
        let view = FocusView(PopoverSamples.focus(.tripPlanner))
        trackForMemoryLeaks(view)
        var actions: [SessionMenuItem.Action] = []
        view.onAction = { actions.append($0) }
        let title = try XCTUnwrap(descendants(of: view).compactMap { $0 as? SessionTitleLabel }.first)

        title.mouseDown(with: try click(count: 1))
        XCTAssertTrue(actions.isEmpty)
        title.mouseDown(with: try click(count: 2))

        XCTAssertEqual(actions, [.rename])
    }

    func test_renaming_replacesTheTitleWithAFieldHoldingTheNameWithItsPlaceholder() throws {
        let view = FocusView(PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true))
        trackForMemoryLeaks(view)

        let field = try XCTUnwrap(view.renameField)

        XCTAssertEqual(field.stringValue, "Trip planner chat")
        XCTAssertEqual(field.placeholderString, "Session name")
        XCTAssertEqual(field.accessibilityLabel(), "Session name")
        XCTAssertTrue(field.isEditable)
        XCTAssertTrue(descendants(of: view).compactMap { $0 as? SessionTitleLabel }.isEmpty)
    }

    func test_renameField_commitsOnReturnAndCancelsOnEscapeNeitherGoingFurther() throws {
        let view = FocusView(PopoverSamples.focus(.tripPlanner, renaming: true))
        trackForMemoryLeaks(view)
        let field = try XCTUnwrap(view.renameField)
        var committed: [String] = []
        var cancels = 0
        field.onCommit = { committed.append($0) }
        field.onCancel = { cancels += 1 }
        field.stringValue = "Checkout"

        let returnHandled = field.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:)))
        let escapeHandled = field.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:)))
        let otherHandled = field.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.moveLeft(_:)))

        XCTAssertEqual(committed, ["Checkout"])
        XCTAssertEqual(cancels, 1)
        XCTAssertTrue(returnHandled)
        XCTAssertTrue(escapeHandled)
        XCTAssertFalse(otherHandled)
    }

    func test_display_keepsWhatsTypedAsTheScreenIsRedrawnAndDropsItOnceRenamingEnds() throws {
        let sut = makeSUT()
        let renaming = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true)
        sut.display(.session(back: "All sessions", session: renaming))
        let field = try XCTUnwrap(renameField(in: sut))
        field.stringValue = "Trip to Rome"
        field.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))

        sut.display(.session(back: "All sessions", session: renaming))
        XCTAssertEqual(renameField(in: sut)?.stringValue, "Trip to Rome")

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")))
        sut.display(.session(back: "All sessions", session: renaming))
        XCTAssertEqual(renameField(in: sut)?.stringValue, "Trip planner chat")
    }

    func test_display_keepsTheCaretAndSelectionAsTheScreenIsRedrawn() throws {
        let (sut, window) = inWindow(makeSUT())
        defer { window.close() }
        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true)))
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        editor.setSelectedRange(NSRange(location: 0, length: 4))

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner", renaming: true)))

        let redrawn = try XCTUnwrap(window.firstResponder as? NSTextView)
        XCTAssertEqual(redrawn.string, "Trip planner chat")
        XCTAssertEqual(redrawn.selectedRange(), NSRange(location: 0, length: 4))
    }

    func test_commitOrCancelInTheStack_isReportedAndDropsTheDraft() throws {
        let sut = makeSUT()
        var committed: [String] = []
        var cancels = 0
        sut.onCommitRename = { committed.append($0) }
        sut.onCancelRename = { cancels += 1 }
        let renaming = PopoverSamples.focus(.tripPlanner, renaming: true)
        sut.display(.session(back: "All sessions", session: renaming))
        let field = try XCTUnwrap(renameField(in: sut))
        field.stringValue = "Checkout"
        field.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))

        field.onCommit(field.stringValue)
        sut.display(.session(back: "All sessions", session: renaming))
        try XCTUnwrap(renameField(in: sut)).onCancel()

        XCTAssertEqual(committed, ["Checkout"])
        XCTAssertEqual(cancels, 1)
        XCTAssertEqual(renameField(in: sut)?.stringValue, "")
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> PopoverContentStack {
        let sut = PopoverContentStack()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func renameField(in stack: PopoverContentStack) -> RenameField? {
        stack.arrangedSubviews.lazy.compactMap { ($0 as? FocusView)?.renameField }.first
    }

    private func click(count: Int) throws -> NSEvent {
        try XCTUnwrap(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0,
                clickCount: count, pressure: 1))
    }
}

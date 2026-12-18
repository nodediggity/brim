import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PressableRowTests: XCTestCase {
    func test_hover_showsTheHoverColourAndLeavingShowsTheRestingOne() throws {
        let (sut, _) = makeSUTInWindow()

        sut.mouseEntered(with: try enterExit(.mouseEntered))
        XCTAssertEqual(sut.fillColor, .red)

        sut.mouseExited(with: try enterExit(.mouseExited))
        XCTAssertEqual(sut.fillColor, .clear)
    }

    func test_hover_easesInAndOutButEnteringAgainOrOtherColourChangesDontFade() throws {
        // Out of a window, as views in a hidden one are shown at rest.
        let sut = makeSUT()
        sut.hoverColor = .red
        sut.motion = MotionPlayer(reduceMotion: { false })

        sut.mouseEntered(with: try enterExit(.mouseEntered))
        XCTAssertEqual((sut.layer?.animation(forKey: MotionPlayer.crossFadeKey) as? CATransition)?.duration, 0.12)
        sut.layer?.removeAllAnimations()
        sut.mouseEntered(with: try enterExit(.mouseEntered))
        sut.restingColor = .blue
        XCTAssertNil(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey))

        sut.mouseExited(with: try enterExit(.mouseExited))
        XCTAssertNotNil(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey))
    }

    func test_windowResigningKey_clearsTheHoverAsThePointersLeavingIsntToldThen() throws {
        let (sut, window) = makeSUTInWindow()
        sut.mouseEntered(with: try enterExit(.mouseEntered))

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)

        XCTAssertEqual(sut.fillColor, .clear)
    }

    func test_anotherWindowResigningKey_leavesTheHover() throws {
        let (sut, _) = makeSUTInWindow()
        sut.mouseEntered(with: try enterExit(.mouseEntered))

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: NSWindow())

        XCTAssertEqual(sut.fillColor, .red)
    }

    func test_canBecomeKeyView_onlyWhenEnabledUnderFullKeyboardAccessOrVoiceOver() {
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let sut = makeSUT()

        PressableRow.keyboardReaches = { true }
        XCTAssertTrue(sut.canBecomeKeyView)
        XCTAssertTrue(sut.acceptsFirstResponder)
        sut.isEnabled = false
        XCTAssertFalse(sut.canBecomeKeyView)

        sut.isEnabled = true
        PressableRow.keyboardReaches = { false }
        XCTAssertFalse(sut.canBecomeKeyView)
    }

    func test_keyDown_ofSpaceReturnOrEnterPressesAFocusedRowOtherKeysPassOnAndADisabledRowIgnoresThem() throws {
        let (sut, _) = makeSUTInWindow()
        var presses = 0
        sut.onPress = { presses += 1 }

        for code: UInt16 in [49, 36, 76, 0] { sut.keyDown(with: try key(code)) }
        XCTAssertEqual(presses, 3)

        sut.isEnabled = false
        sut.keyDown(with: try key(49))
        XCTAssertEqual(presses, 3)
    }

    func test_keyDown_heldPressesOnceAsAButtonDoesAndWithAModifierDoesntPress() throws {
        let (sut, _) = makeSUTInWindow()
        var presses = 0
        sut.onPress = { presses += 1 }

        sut.keyDown(with: try key(49))
        sut.keyDown(with: try key(49, isARepeat: true))
        sut.keyDown(with: try key(36, modifiers: .command))
        sut.keyDown(with: try key(36, modifiers: .option))

        XCTAssertEqual(presses, 1)
    }

    func test_tab_movesThePanelsFocusFromRowToRowHoweverOftenItsRowsAreRebuilt() {
        PressableRow.keyboardReaches = { true }
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let panel = MenuBarPanel()
        let rows = (0..<3).map { _ in makeSUT() }
        let stack = NSStackView(views: Array(rows.prefix(2)))
        stack.orientation = .vertical
        panel.contentView = stack
        panel.makeFirstResponder(rows[0])
        panel.selectNextKeyView(nil)
        XCTAssertTrue(panel.firstResponder === rows[1])

        stack.removeView(rows[1])
        stack.addView(rows[2], in: .bottom)
        panel.makeFirstResponder(rows[0])
        panel.selectNextKeyView(nil)
        XCTAssertTrue(panel.firstResponder === rows[2])
    }

    func test_tab_passesAHiddenRowAsInAPaneThePopoverIsntShowing() {
        PressableRow.keyboardReaches = { true }
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let pane = NSView()
        let sut = makeSUT()
        pane.addSubview(sut)

        pane.isHidden = true

        XCTAssertFalse(sut.canBecomeKeyView)
    }

    func test_focusRing_followsTheRoundedCorners() {
        let sut = makeSUT()
        sut.frame = NSRect(x: 0, y: 0, width: 100, height: 30)

        XCTAssertEqual(sut.focusRingMaskBounds, sut.bounds)
        XCTAssertNotEqual(sut.focusRingType, .none)
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> PressableRow {
        let sut = PressableRow()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func makeSUTInWindow(file: StaticString = #filePath, line: UInt = #line) -> (PressableRow, NSWindow) {
        let sut = makeSUT(file: file, line: line)
        sut.hoverColor = .red
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 40), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(sut)
        trackForMemoryLeaks(window, file: file, line: line)
        return (sut, window)
    }

    private func key(_ code: UInt16, isARepeat: Bool = false, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil, characters: " ",
                charactersIgnoringModifiers: " ",
                isARepeat: isARepeat, keyCode: code))
    }

    private func enterExit(_ type: NSEvent.EventType) throws -> NSEvent {
        try XCTUnwrap(
            NSEvent.enterExitEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0,
                userData: nil))
    }
}

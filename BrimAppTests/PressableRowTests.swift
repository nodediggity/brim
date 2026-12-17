import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct PressableRowTests {
    @Test("Hovering shows the hover colour, and leaving shows the resting one") func hover() throws {
        let (sut, _) = makeSUT()

        sut.mouseEntered(with: try enterExit(.mouseEntered))
        #expect(sut.fillColor == .red)

        sut.mouseExited(with: try enterExit(.mouseExited))
        #expect(sut.fillColor == .clear)
    }

    @Test("The hover eases in and out; entering again or other changes of colour don't fade") func hoverEases() throws {
        // Out of a window, as views in a hidden one are shown at rest.
        let sut = PressableRow()
        sut.hoverColor = .red
        sut.motion = MotionPlayer(reduceMotion: { false })

        sut.mouseEntered(with: try enterExit(.mouseEntered))
        #expect((sut.layer?.animation(forKey: MotionPlayer.crossFadeKey) as? CATransition)?.duration == 0.12)
        sut.layer?.removeAllAnimations()
        sut.mouseEntered(with: try enterExit(.mouseEntered))
        sut.restingColor = .blue
        #expect(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey) == nil)

        sut.mouseExited(with: try enterExit(.mouseExited))
        #expect(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey) != nil)
    }

    @Test("Its window closing clears the hover, as the pointer's leaving isn't told then") func closingClearsTheHover() throws {
        let (sut, window) = makeSUT()
        sut.mouseEntered(with: try enterExit(.mouseEntered))

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)

        #expect(sut.fillColor == .clear)
    }

    @Test("Another window closing leaves the hover") func otherWindow() throws {
        let (sut, _) = makeSUT()
        sut.mouseEntered(with: try enterExit(.mouseEntered))

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: NSWindow())

        #expect(sut.fillColor == .red)
    }

    @Test("Under Full Keyboard Access or VoiceOver an enabled row is a key view; otherwise the keyboard passes it by") func keyView() {
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let sut = PressableRow()

        PressableRow.keyboardReaches = { true }
        #expect(sut.canBecomeKeyView)
        #expect(sut.acceptsFirstResponder)
        sut.isEnabled = false
        #expect(!sut.canBecomeKeyView)

        sut.isEnabled = true
        PressableRow.keyboardReaches = { false }
        #expect(!sut.canBecomeKeyView)
    }

    @Test("Space, Return and Enter press a focused row; other keys pass on, and a disabled row ignores them") func keys() throws {
        let (sut, _) = makeSUT()
        var presses = 0
        sut.onPress = { presses += 1 }

        for code: UInt16 in [49, 36, 76, 0] { sut.keyDown(with: try key(code)) }
        #expect(presses == 3)

        sut.isEnabled = false
        sut.keyDown(with: try key(49))
        #expect(presses == 3)
    }

    @Test("A held key presses once, as a button does, and a key with a modifier doesn't press") func heldAndModifiedKeys() throws {
        let (sut, _) = makeSUT()
        var presses = 0
        sut.onPress = { presses += 1 }

        sut.keyDown(with: try key(49))
        sut.keyDown(with: try key(49, isARepeat: true))
        sut.keyDown(with: try key(36, modifiers: .command))
        sut.keyDown(with: try key(36, modifiers: .option))

        #expect(presses == 1)
    }

    @Test("Tab moves the panel's focus from row to row, however often its rows are rebuilt") func tab() {
        PressableRow.keyboardReaches = { true }
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let panel = MenuBarPanel()
        let rows = (0..<3).map { _ in PressableRow() }
        let stack = NSStackView(views: Array(rows.prefix(2)))
        stack.orientation = .vertical
        panel.contentView = stack
        panel.makeFirstResponder(rows[0])
        panel.selectNextKeyView(nil)
        #expect(panel.firstResponder === rows[1])

        stack.removeView(rows[1])
        stack.addView(rows[2], in: .bottom)
        panel.makeFirstResponder(rows[0])
        panel.selectNextKeyView(nil)
        #expect(panel.firstResponder === rows[2])
    }

    @Test("Tab passes a row that's hidden, as in a pane the popover isn't showing") func hiddenRowIsPassed() {
        PressableRow.keyboardReaches = { true }
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let pane = NSView()
        let sut = PressableRow()
        pane.addSubview(sut)

        pane.isHidden = true

        #expect(!sut.canBecomeKeyView)
    }

    @Test("Its focus ring follows its rounded corners") func focusRing() {
        let sut = PressableRow()
        sut.frame = NSRect(x: 0, y: 0, width: 100, height: 30)

        #expect(sut.focusRingMaskBounds == sut.bounds)
        #expect(sut.focusRingType != .none)
    }

    private func makeSUT() -> (PressableRow, NSWindow) {
        let sut = PressableRow()
        sut.hoverColor = .red
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 40), styleMask: [], backing: .buffered, defer: true)
        window.contentView?.addSubview(sut)
        return (sut, window)
    }

    private func key(_ code: UInt16, isARepeat: Bool = false, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil, characters: " ",
                charactersIgnoringModifiers: " ",
                isARepeat: isARepeat, keyCode: code))
    }

    private func enterExit(_ type: NSEvent.EventType) throws -> NSEvent {
        try #require(
            NSEvent.enterExitEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0,
                userData: nil))
    }
}

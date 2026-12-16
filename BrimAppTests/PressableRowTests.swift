@testable import BrimApp
import Cocoa
import Testing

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

    private func makeSUT() -> (PressableRow, NSWindow) {
        let sut = PressableRow()
        sut.hoverColor = .red
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 40), styleMask: [], backing: .buffered, defer: true)
        window.contentView?.addSubview(sut)
        return (sut, window)
    }

    private func enterExit(_ type: NSEvent.EventType) throws -> NSEvent {
        try #require(NSEvent.enterExitEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
    }
}

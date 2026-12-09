import AppKit
import Testing
@testable import BrimApp

@MainActor
struct MenuBarPanelTests {

    @Test("The panel hangs from the item, its left edge under the item's")
    func placementUnderTheItem() {
        let origin = MenuBarPanelPlacement.origin(for: size, under: item(x: 900), in: visible)

        #expect(origin == CGPoint(x: 900, y: 1_070 - 300))
    }

    @Test("Near the screen's right edge the panel slides left, 8 from it")
    func placementAtTheRightEdge() {
        let origin = MenuBarPanelPlacement.origin(for: size, under: item(x: 1_800), in: visible)

        let rightEdge: CGFloat = 1_920 - 8
        #expect(origin.x == rightEdge - size.width)
    }

    @Test("The panel never starts left of the screen's left edge plus 8")
    func placementAtTheLeftEdge() {
        let wide = CGSize(width: 2_000, height: 300)

        let origin = MenuBarPanelPlacement.origin(for: wide, under: item(x: 100), in: visible)

        #expect(origin.x == 8)
    }

    @Test("The room for the panel runs from the item's bottom to 8 above the screen's")
    func room() {
        let aboveTheDock = CGRect(x: 0, y: 80, width: 1_920, height: 990)

        let room = MenuBarPanelPlacement.room(under: item(x: 900), in: aboveTheDock)

        let expected: CGFloat = 1_070 - 80 - 8
        #expect(room == expected)
    }

    @Test("Toggling shows the panel, and toggling again closes it")
    func toggles() throws {
        let (sut, button, cleanup) = makeSUT()
        defer { cleanup() }

        sut.toggle(under: button)
        #expect(sut.isShown)
        sut.toggle(under: button)

        #expect(!sut.isShown)
    }

    @Test("The panel closes when it stops being key, as after a click outside")
    func closesWhenNoLongerKey() {
        let (sut, button, cleanup) = makeSUT()
        defer { cleanup() }
        sut.toggle(under: button)

        sut.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: sut.panel))

        #expect(!sut.isShown)
    }

    @Test("Each opening is told first, and only openings")
    func toldBeforeShowing() {
        let (sut, button, cleanup) = makeSUT()
        defer { cleanup() }
        var shownWhenTold: [Bool] = []
        sut.onWillShow = { _, _ in shownWhenTold.append(sut.isShown) }

        sut.toggle(under: button)
        sut.toggle(under: button)
        sut.toggle(under: button)

        #expect(shownWhenTold == [false, false])
    }

    @Test("An opening is told the room below the item")
    func toldTheRoom() throws {
        let (sut, button, cleanup) = makeSUT()
        defer { cleanup() }
        let window = try #require(button.window)
        let item = window.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = try #require((window.screen ?? NSScreen.main)?.visibleFrame)
        var told: [CGFloat] = []
        sut.onWillShow = { room, _ in told.append(room) }

        sut.toggle(under: button)

        #expect(told == [MenuBarPanelPlacement.room(under: item, in: visible)])
    }

    @Test("Escape is handed to the controller's handler")
    func escape() {
        let (sut, button, cleanup) = makeSUT()
        defer { cleanup() }
        var escapes = 0
        sut.onEscape = { escapes += 1 }
        sut.toggle(under: button)

        sut.panel.cancelOperation(nil)

        #expect(escapes == 1)
    }

    // MARK: - Helpers

    private let size = CGSize(width: 360, height: 300)
    /// A 1920 by 1080 screen whose menu bar is 10 tall.
    private let visible = CGRect(x: 0, y: 0, width: 1_920, height: 1_070)

    private func item(x: CGFloat) -> CGRect {
        CGRect(x: x, y: 1_070, width: 40, height: 10)
    }

    private func makeSUT() -> (MenuBarPanelController, NSStatusBarButton, () -> Void) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let sut = MenuBarPanelController(content: NSViewController.empty)
        return (sut, statusItem.button!, {
            sut.close()
            NSStatusBar.system.removeStatusItem(statusItem)
        })
    }
}

private extension NSViewController {
    static var empty: NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: 360, height: 300))
        return controller
    }
}

import AppKit
import BrimCore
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

    @Test("Fitting for a change the user made animates the panel to the content's size, its top kept under the item")
    func fitsAnimated() async throws {
        let content = SizedContent(height: 300)
        let (sut, button, cleanup) = makeSUT(content)
        defer { cleanup() }
        sut.toggle(under: button)
        let top = sut.panel.frame.maxY
        content.height = 500

        sut.fitToContent(as: .layout)

        #expect(sut.panel.frame.height == 300)
        #expect(content.view.frame.height == 500)
        #expect(content.view.frame.maxY == sut.panel.contentView?.bounds.maxY)
        #expect(await eventually { sut.panel.frame.height == 500 })
        #expect(sut.panel.frame.maxY == top)
        #expect(content.view.frame.minY == 0)
    }

    @Test("Closed while it animates, the panel opens again at the content's size at once") func closedWhileAnimating() async throws {
        let content = SizedContent(height: 300)
        let (sut, button, cleanup) = makeSUT(content)
        defer { cleanup() }
        sut.toggle(under: button)
        content.height = 500
        sut.fitToContent(as: .layout)

        sut.toggle(under: button)
        content.height = 200
        sut.toggle(under: button)

        #expect(sut.panel.frame.height == 200)
        try await Task.sleep(for: .milliseconds(600))
        #expect(sut.panel.frame.height == 200)
    }

    @Test("A size taken at once while the panel animates becomes the animation's end, as live updates come mid-way")
    func atOnceWhileAnimating() async throws {
        let content = SizedContent(height: 300)
        let (sut, button, cleanup) = makeSUT(content)
        defer { cleanup() }
        sut.toggle(under: button)
        content.height = 500
        sut.fitToContent(as: .layout)

        content.height = 400
        sut.fitToContent()

        #expect(sut.panel.frame.height == 300)
        #expect(await eventually { !sut.isAnimating })
        #expect(sut.panel.frame.height == 400)
    }

    @Test("With Reduce Motion the panel takes its new size at once") func reduceMotion() {
        let content = SizedContent(height: 300)
        let (sut, button, cleanup) = makeSUT(content)
        defer { cleanup() }
        sut.motion = MotionPlayer(reduceMotion: { true })
        sut.toggle(under: button)
        content.height = 500

        sut.fitToContent(as: .expand)

        #expect(sut.panel.frame.height == 500)
    }

    @Test("Closing stops the panel where it is") func closingStops() async throws {
        let content = SizedContent(height: 300)
        let (sut, button, cleanup) = makeSUT(content)
        defer { cleanup() }
        sut.toggle(under: button)
        content.height = 500
        sut.fitToContent(as: .layout)
        try await Task.sleep(for: .milliseconds(50))

        sut.close()
        let closed = sut.panel.frame

        try await Task.sleep(for: .milliseconds(600))
        #expect(sut.panel.frame == closed)
        #expect(closed.height < 500)
    }

    @Test("Once let go, the panel is released, though it was animating") func releasedWhileAnimating() {
        weak var weakPanel: MenuBarPanel?
        autoreleasepool {
            let content = SizedContent(height: 300)
            let (sut, button, cleanup) = makeSUT(content)
            sut.toggle(under: button)
            content.height = 500
            sut.fitToContent(as: .layout)
            cleanup()
            weakPanel = sut.panel
        }

        #expect(weakPanel == nil)
    }

    @Test("Fitting for anything else takes the content's size at once") func fitsAtOnce() throws {
        let content = SizedContent(height: 300)
        let (sut, button, cleanup) = makeSUT(content)
        defer { cleanup() }
        sut.toggle(under: button)
        let top = sut.panel.frame.maxY
        content.height = 200

        sut.fitToContent()

        #expect(sut.panel.frame.height == 200)
        #expect(sut.panel.frame.maxY == top)
        #expect(content.view.frame == sut.panel.contentView?.bounds)
    }

    // MARK: - Helpers

    private let size = CGSize(width: 360, height: 300)
    /// A 1920 by 1080 screen whose menu bar is 10 tall.
    private let visible = CGRect(x: 0, y: 0, width: 1_920, height: 1_070)

    private func item(x: CGFloat) -> CGRect {
        CGRect(x: x, y: 1_070, width: 40, height: 10)
    }

    private func makeSUT(_ content: NSViewController? = nil) -> (MenuBarPanelController, NSStatusBarButton, () -> Void) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let sut = MenuBarPanelController(content: content ?? .empty)
        sut.motion = MotionPlayer(reduceMotion: { false })
        // On screen, where the display drives the panel's animations.
        placeUnderTheMenuBar(statusItem)
        return (
            sut, statusItem.button!,
            {
                sut.close()
                NSStatusBar.system.removeStatusItem(statusItem)
            }
        )
    }
}

extension NSViewController {
    fileprivate static var empty: NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: 360, height: 300))
        return controller
    }
}

/// Content whose height is set by a constraint, so its fitting size follows it.
private final class SizedContent: NSViewController {
    private let heightConstraint: NSLayoutConstraint

    var height: CGFloat {
        get { heightConstraint.constant }
        set { heightConstraint.constant = newValue }
    }

    init(height: CGFloat) {
        let view = NSView()
        heightConstraint = view.heightAnchor.constraint(equalToConstant: height)
        super.init(nibName: nil, bundle: nil)
        self.view = view
        NSLayoutConstraint.activate([view.widthAnchor.constraint(equalToConstant: 360), heightConstraint])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

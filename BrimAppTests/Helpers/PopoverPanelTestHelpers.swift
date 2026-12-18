import AppKit
import BrimCore
import XCTest

@testable import BrimApp

extension XCTestCase {
    /// The popover in its panel and the tracking behind it, composed as the app composes them. The panel goes on no
    /// screen, and its animations move only as `time` is advanced. The panel and the popover are tracked for leaks.
    /// The panel holds the tracking weakly, as the app's delegate owns it, so a test keeps it while it uses the panel.
    @MainActor
    func makePopoverPanel(
        dependencies: AppDependencies = AppDependencies(), showCompareWindow: @escaping () -> Void = {}, file: StaticString = #filePath,
        line: UInt = #line
    ) -> (panel: MenuBarPanelController, popover: PopoverViewController, tracking: Tracking, time: ManualAnimationClock) {
        let tracking = Tracking(
            menuBar: MenuBarGlyphViewDummy(), history: dependencies.history, names: dependencies.sessionNames, settings: dependencies.settings,
            inspectorView: dependencies.inspectorView, exportFiles: dependencies.exportFiles, relaunching: dependencies.relaunching,
            storeFailed: dependencies.storeFailed)
        let panel = PopoverComposer.panel(tracking: tracking, dependencies: dependencies, showCompareWindow: showCompareWindow)
        let popover = panel.content as! PopoverViewController
        let time = ManualAnimationClock()
        panel.motion = MotionPlayer(reduceMotion: { false })
        panel.animationClock = time.clock
        panel.orderFront = { _ in }
        panel.orderOut = { _ in }
        tracking.onChange = { [weak panel] in panel?.refresh() }
        trackForMemoryLeaks(panel, file: file, line: line)
        trackForMemoryLeaks(panel.panel, file: file, line: line)
        trackForMemoryLeaks(popover, file: file, line: line)
        return (panel, popover, tracking, time)
    }
}

extension MenuBarPanelController {
    /// Opens the panel, unless it's open, under a status item at the top of a 1920 by 1080 screen.
    func open() {
        guard !isShown else { return }
        show(under: CGRect(x: 900, y: 1_070, width: 40, height: 10), in: CGRect(x: 0, y: 0, width: 1_920, height: 1_070))
    }
}

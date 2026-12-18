import AppKit
import BrimCore
import XCTest

@testable import BrimApp

@MainActor
final class WindowShowingTests: XCTestCase {
    func test_paneWindow_showWindowOrdersItFrontOnceToldAndCloseMarksItClosed() {
        let sut = PaneWindowController(frameName: "WindowShowingTests \(UUID())", minimumHeight: 400)
        var told = 0
        var orderedFront: [NSWindow?] = []
        sut.onWillShow = { told += 1 }
        sut.orderFront = { orderedFront.append($0) }

        sut.showWindow(nil)
        XCTAssertTrue(sut.isShown)
        XCTAssertEqual(told, 1)
        XCTAssertEqual(orderedFront, [sut.window])

        sut.close()
        XCTAssertFalse(sut.isShown)
    }

    func test_settingsWindow_showWindowOrdersItFrontOnceToldAndCloseMarksItClosed() {
        let sut = SettingsWindowController()
        var told = 0
        var orderedFront: [NSWindow?] = []
        sut.onWillShow = { told += 1 }
        sut.orderFront = { orderedFront.append($0) }

        sut.showWindow(nil)
        XCTAssertTrue(sut.isShown)
        XCTAssertEqual(told, 1)
        XCTAssertEqual(orderedFront, [sut.window])

        sut.close()
        XCTAssertFalse(sut.isShown)
    }

    func test_inspectorWindow_presentsChangesOnlyWhileShown() {
        let tracking = makeTracking()
        let sut = InspectorComposer.window(tracking: tracking, dependencies: AppDependencies(), showCompareWindow: {})
        tracking.onChange = { [weak sut] in sut?.refresh() }
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        tracking.inspector.moveToWindow()
        let subtitleBeforeShowing = sut.window?.subtitle

        completeRequest("r1", in: tracking)
        XCTAssertEqual(sut.window?.subtitle, subtitleBeforeShowing, "presented while closed")

        sut.showWindow(nil)
        completeRequest("r2", in: tracking)
        XCTAssertEqual(sut.window?.subtitle.hasSuffix("2 requests"), true)

        sut.close()
        completeRequest("r3", in: tracking)
        XCTAssertEqual(sut.window?.subtitle.hasSuffix("2 requests"), true, "presented after closing")
    }

    // MARK: - Helpers

    private func makeTracking() -> Tracking {
        Tracking(
            menuBar: MenuBarGlyphViewDummy(), history: NullEventArchive(), names: NullSessionNamesStore(), settings: NullSettingsStore(),
            inspectorView: NullInspectorViewStore(), exportFiles: AtomicFileWriter(), storeFailed: { _ in })
    }

    private func completeRequest(_ request: RequestID, in tracking: Tracking) {
        tracking.apply(event(.requestStarted(.init(session: "s1", request: request))))
        tracking.apply(
            event(.requestCompleted(.init(session: "s1", request: request, usage: .init(input: 900, output: 100, total: 1_000, exactness: .exact)))))
    }

    private func event(_ payload: Event.Payload) -> Event {
        Event(timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: payload)
    }
}

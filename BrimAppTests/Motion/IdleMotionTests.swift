import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class IdleMotionTests: XCTestCase {
    func test_update_runsOnceShownAndStopsOnceNoLongerShown() {
        let (sut, runs) = makeSUT()

        sut.update(isShown: true)
        sut.update(isShown: true)
        XCTAssertEqual(runs.log, ["start"])

        sut.update(isShown: false)
        XCTAssertEqual(runs.log, ["start", "stop"])
    }

    func test_update_withReduceMotionDoesntRun() {
        let (sut, runs) = makeSUT(reduceMotion: { true })

        sut.update(isShown: true)

        XCTAssertEqual(runs.log, [])
    }

    func test_settingChange_followsReduceMotionAsItChanges() {
        let center = NotificationCenter()
        var reduceMotion = false
        let (sut, runs) = makeSUT(reduceMotion: { reduceMotion }, center: center)
        sut.update(isShown: true)

        reduceMotion = true
        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        reduceMotion = false
        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)

        XCTAssertEqual(runs.log, ["start", "stop", "start"])
    }

    func test_settingChange_whileHiddenDoesntStart() {
        let center = NotificationCenter()
        let (sut, runs) = makeSUT(center: center)

        withExtendedLifetime(sut) {
            center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        }

        XCTAssertEqual(runs.log, [])
    }

    func test_follow_runsWhileTheWindowIsOnScreenAsAClosedPanelKeepsItsViews() {
        let screen = Screen()
        let window = makeWindow()
        let (sut, runs) = makeSUT(isOnScreen: { _ in screen.showsTheWindow })

        sut.follow(window)
        screen.showsTheWindow = false
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        screen.showsTheWindow = true
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        sut.follow(nil)
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)

        XCTAssertEqual(runs.log, ["start", "stop", "start", "stop"])
    }

    func test_follow_isntMovedByAnotherWindowsChanges() {
        let screen = Screen()
        let window = makeWindow()
        let (sut, runs) = makeSUT(isOnScreen: { _ in screen.showsTheWindow })
        sut.follow(window)

        screen.showsTheWindow = false
        withExtendedLifetime(sut) {
            NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: makeWindow())
        }

        XCTAssertEqual(runs.log, ["start"])
    }

    // MARK: - Helpers

    private final class Runs {
        var log: [String] = []
    }

    private final class Screen {
        var showsTheWindow = true
    }

    private func makeSUT(
        reduceMotion: @escaping () -> Bool = { false }, isOnScreen: @escaping @MainActor (NSWindow) -> Bool = { _ in true },
        center: NotificationCenter = NotificationCenter(), file: StaticString = #filePath, line: UInt = #line
    ) -> (IdleMotion, Runs) {
        let runs = Runs()
        let sut = IdleMotion(
            reduceMotion: reduceMotion, isOnScreen: isOnScreen, center: center, start: { runs.log.append("start") },
            stop: { runs.log.append("stop") })
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, runs)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }
}

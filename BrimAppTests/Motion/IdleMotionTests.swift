import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct IdleMotionTests {
    @Test("It runs once shown, and stops once no longer shown") func shown() {
        let (sut, runs) = makeSUT()

        sut.update(isShown: true)
        sut.update(isShown: true)
        #expect(runs.log == ["start"])

        sut.update(isShown: false)
        #expect(runs.log == ["start", "stop"])
    }

    @Test("With Reduce Motion it doesn't run") func reduceMotion() {
        let (sut, runs) = makeSUT(reduceMotion: true)

        sut.update(isShown: true)

        #expect(runs.log == [])
    }

    @Test("It follows Reduce Motion as the setting changes") func followsTheSetting() {
        let center = NotificationCenter()
        var reduceMotion = false
        let runs = Runs()
        let sut = IdleMotion(reduceMotion: { reduceMotion }, center: center, start: { runs.log.append("start") }, stop: { runs.log.append("stop") })
        sut.update(isShown: true)

        reduceMotion = true
        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        reduceMotion = false
        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)

        #expect(runs.log == ["start", "stop", "start"])
    }

    @Test("Hidden, it doesn't start as the setting changes") func hiddenIgnoresTheSetting() {
        let center = NotificationCenter()
        let runs = Runs()
        let sut = IdleMotion(reduceMotion: { false }, center: center, start: { runs.log.append("start") }, stop: { runs.log.append("stop") })

        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)

        #expect(runs.log == [])
        _ = sut
    }

    @Test("Following a window, it runs while the window is on screen, as a closed panel keeps its views")
    func followsTheWindow() {
        let runs = Runs()
        let screen = Screen()
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        let sut = IdleMotion(
            reduceMotion: { false }, isOnScreen: { _ in screen.showsTheWindow }, center: NotificationCenter(),
            start: { runs.log.append("start") }, stop: { runs.log.append("stop") })

        sut.follow(window)
        screen.showsTheWindow = false
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        screen.showsTheWindow = true
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        sut.follow(nil)
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)

        #expect(runs.log == ["start", "stop", "start", "stop"])
    }

    @Test("Another window's changes don't move it") func otherWindow() {
        let runs = Runs()
        let screen = Screen()
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        let sut = IdleMotion(
            reduceMotion: { false }, isOnScreen: { _ in screen.showsTheWindow }, center: NotificationCenter(),
            start: { runs.log.append("start") }, stop: { runs.log.append("stop") })
        sut.follow(window)

        screen.showsTheWindow = false
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: NSWindow())

        #expect(runs.log == ["start"])
    }

    // MARK: - Helpers

    private final class Runs {
        var log: [String] = []
    }

    private final class Screen {
        var showsTheWindow = true
    }

    private func makeSUT(reduceMotion: Bool = false) -> (IdleMotion, Runs) {
        let runs = Runs()
        let sut = IdleMotion(
            reduceMotion: { reduceMotion }, center: NotificationCenter(), start: { runs.log.append("start") }, stop: { runs.log.append("stop") })
        return (sut, runs)
    }
}

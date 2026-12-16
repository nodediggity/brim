@testable import BrimApp
import Cocoa
import Testing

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

    // MARK: - Helpers

    private final class Runs {
        var log: [String] = []
    }

    private func makeSUT(reduceMotion: Bool = false) -> (IdleMotion, Runs) {
        let runs = Runs()
        let sut = IdleMotion(
            reduceMotion: { reduceMotion }, center: NotificationCenter(), start: { runs.log.append("start") }, stop: { runs.log.append("stop") })
        return (sut, runs)
    }
}

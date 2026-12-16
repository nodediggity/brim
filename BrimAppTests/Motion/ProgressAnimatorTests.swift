@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct ProgressAnimatorTests {
    @Test("It starts at 0 and, with no display drawing, lands on 1 once the timing's length has passed") func lands() async throws {
        let sut = ProgressAnimator()
        sut.makeLink = Self.pausedLink
        var steps: [Double] = []

        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { steps.append($0) }

        #expect(sut.progress == 0)
        #expect(sut.isRunning)
        try await Task.sleep(for: .milliseconds(300))
        #expect(sut.progress == 1)
        #expect(steps.last == 1)
        #expect(!sut.isRunning)
        let landed = steps.count
        sut.stop()
        #expect(steps.count == landed)
    }

    @Test("Stopped, it goes to its end at once") func stop() {
        let sut = ProgressAnimator()
        sut.makeLink = Self.pausedLink
        var steps: [Double] = []
        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { steps.append($0) }

        sut.stop()

        #expect(sut.progress == 1)
        #expect(steps == [0, 1])
        #expect(!sut.isRunning)
    }

    @Test("Before it runs, it's at its end") func atRest() {
        #expect(ProgressAnimator().progress == 1)
    }

    private static func pausedLink(_ view: NSView, _ target: Any, _ selector: Selector) -> CADisplayLink {
        let link = view.displayLink(target: target, selector: selector)
        link.isPaused = true
        return link
    }
}

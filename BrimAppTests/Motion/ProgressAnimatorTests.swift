import BrimCore
import Cocoa
import Testing

@testable import BrimApp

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

    @Test("Carrying on a run that began earlier, it starts part-way and lands when that run would have") func carriesOn() async throws {
        let sut = ProgressAnimator()
        sut.makeLink = Self.pausedLink
        var steps: [Double] = []
        let timing = Motion.Timing(.easeOut, 0.4)

        sut.run(on: NSView(), timing, startedAt: CACurrentMediaTime() - 0.2) { steps.append($0) }

        #expect(sut.progress > 0.6 && sut.progress < 0.9)
        #expect(steps == [sut.progress])
        try await Task.sleep(for: .milliseconds(320))
        #expect(sut.progress == 1)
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

    @Test("Cancelled, it stops where it is, with no last step") func cancel() async throws {
        let sut = ProgressAnimator()
        sut.makeLink = Self.pausedLink
        var steps: [Double] = []
        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { steps.append($0) }

        sut.cancel()

        try await Task.sleep(for: .milliseconds(300))
        #expect(steps == [0])
        #expect(!sut.isRunning)
    }

    @Test("Run again, it leaves the run before where it was") func runAgain() {
        let sut = ProgressAnimator()
        sut.makeLink = Self.pausedLink
        var first: [Double] = []
        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { first.append($0) }

        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { _ in }

        #expect(first == [0])
        sut.cancel()
    }

    @Test("A run cancelled doesn't end the next one at its own length") func cancelledLanding() async throws {
        let sut = ProgressAnimator()
        sut.makeLink = Self.pausedLink
        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { _ in }
        sut.cancel()

        sut.run(on: NSView(), Motion.Timing(.easeOut, 1)) { _ in }

        try await Task.sleep(for: .milliseconds(300))
        #expect(sut.isRunning)
        sut.cancel()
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

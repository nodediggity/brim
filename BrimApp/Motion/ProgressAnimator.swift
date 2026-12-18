import BrimCore
import Cocoa

/// Steps a progress from 0 to 1 along a timing, a step each frame the display draws. With no display drawing, as when
/// it sleeps, it lands on 1 once the timing's length has passed. Stopped, it goes to 1 at once; cancelled, or run
/// again, it stays where it was.
@MainActor
final class ProgressAnimator {
    private(set) var progress: Double = 1
    var isRunning: Bool { stopFrames != nil }
    var clock = AnimationClock.system
    private var stopFrames: (() -> Void)?
    private var cancelLanding: (() -> Void)?
    /// When the run began, on its clock.
    private(set) var began: CFTimeInterval = 0
    private(set) var timing = Motion.Timing(.spring, 0)
    private var step: (Double) -> Void = { _ in }

    /// `startedAt`, a time on its clock, carries on a run that began then.
    func run(on view: NSView, _ timing: Motion.Timing, startedAt: CFTimeInterval? = nil, step: @escaping (Double) -> Void) {
        cancel()
        let now = clock.now()
        let began = startedAt ?? now
        (self.timing, self.step, self.began, progress) = (timing, step, began, startedAt.map { timing.progress(after: now - $0) } ?? 0)
        stopFrames = clock.frames(view) { [weak self] in self?.tick() }
        cancelLanding = clock.after(max(0, timing.length - (now - began)) + 0.05) { [weak self] in self?.stop() }
        step(progress)
    }

    func cancel() {
        stopFrames?()
        stopFrames = nil
        cancelLanding?()
        cancelLanding = nil
    }

    func stop() {
        guard isRunning else { return }
        cancel()
        progress = 1
        step(1)
    }

    private func tick() {
        let elapsed = clock.now() - began
        guard elapsed < timing.length else { return stop() }
        progress = timing.progress(after: elapsed)
        step(progress)
    }
}

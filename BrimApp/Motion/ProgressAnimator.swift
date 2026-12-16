import BrimCore
import Cocoa

/// Steps a progress from 0 to 1 along a timing, a step each frame the display draws. With no display drawing, as when
/// it sleeps, it lands on 1 once the timing's length has passed. Stopped, it goes to 1 at once; cancelled, or run
/// again, it stays where it was.
@MainActor
final class ProgressAnimator: NSObject {
    private(set) var progress: Double = 1
    var isRunning: Bool { link != nil }
    var makeLink: (NSView, Any, Selector) -> CADisplayLink = { $0.displayLink(target: $1, selector: $2) }
    private var link: CADisplayLink?
    private var landing: Task<Void, Never>?
    /// When the run began, as a media time.
    private(set) var began: CFTimeInterval = 0
    private(set) var timing = Motion.Timing(.spring, 0)
    private var step: (Double) -> Void = { _ in }

    /// `startedAt`, a media time, carries on a run that began then.
    func run(on view: NSView, _ timing: Motion.Timing, startedAt: CFTimeInterval? = nil, step: @escaping (Double) -> Void) {
        cancel()
        let now = CACurrentMediaTime()
        let began = startedAt ?? now
        (self.timing, self.step, self.began, progress) = (timing, step, began, startedAt.map { timing.progress(after: now - $0) } ?? 0)
        let link = makeLink(view, self, #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        landing = Task { [weak self, left = timing.length - (now - began)] in
            try? await Task.sleep(for: .seconds(max(0, left) + 0.05))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
        step(progress)
    }

    func cancel() {
        link?.invalidate()
        link = nil
        landing?.cancel()
        landing = nil
    }

    func stop() {
        guard isRunning else { return }
        cancel()
        progress = 1
        step(1)
    }

    @objc private func tick() {
        let elapsed = CACurrentMediaTime() - began
        guard elapsed < timing.length else { return stop() }
        progress = timing.progress(after: elapsed)
        step(progress)
    }
}

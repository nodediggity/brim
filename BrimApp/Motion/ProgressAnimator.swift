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
    private var began: CFTimeInterval = 0
    private var timing = Motion.Timing(.spring, 0)
    private var step: (Double) -> Void = { _ in }

    func run(on view: NSView, _ timing: Motion.Timing, step: @escaping (Double) -> Void) {
        cancel()
        (self.timing, self.step, began, progress) = (timing, step, CACurrentMediaTime(), 0)
        let link = makeLink(view, self, #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        landing = Task { [weak self, length = timing.length] in
            try? await Task.sleep(for: .seconds(length + 0.05))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
        step(0)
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

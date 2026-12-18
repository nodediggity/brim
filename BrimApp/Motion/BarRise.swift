import BrimCore
import Cocoa

/// A drawn chart's bars that arrived, growing from its baseline with `data` timing; with Reduce Motion they fade in at
/// their height with `live` timing instead. It keeps the bars shown, so each display raises only those new to it, and
/// those still rising carry on.
@MainActor
final class BarRise {
    /// How much of a bar to draw now.
    struct Drawn: Equatable {
        let height: Double
        let opacity: Double
    }

    var rising: Set<String> { Set(began.keys) }
    private var shown: Set<String> = []
    /// When each rising bar began, on the motion's clock.
    private var began: [String: CFTimeInterval] = [:]
    private var timing: Motion.Timing?
    private var fades = false
    private let animator = ProgressAnimator()
    private weak var view: NSView?
    private var clock = AnimationClock.system

    func drawn(_ key: String) -> Drawn {
        guard let began = began[key], let timing else { return Drawn(height: 1, opacity: 1) }
        let progress = timing.progress(after: clock.now() - began)
        return fades ? Drawn(height: 1, opacity: progress) : Drawn(height: progress, opacity: 1)
    }

    /// Shows the bars `keys`, drawn by `view`. Updating what was shown, those new to it rise; otherwise all are drawn whole.
    func show(_ keys: Set<String>, updating: Bool, on view: NSView, with motion: MotionPlayer) {
        let arrived = keys.subtracting(shown)
        shown = keys
        self.view = view
        guard updating else { return reset() }
        let fades = motion.timing(of: .data) == nil
        let kind: Motion = fades ? .live : .data
        guard !arrived.isEmpty, motion.animates(view, as: kind), let timing = motion.timing(of: kind) else { return }
        (self.timing, self.fades, clock) = (timing, fades, motion.clock)
        let now = clock.now()
        for key in arrived { began[key] = now }
        animator.clock = clock
        animator.run(on: view, timing) { [weak self] _ in self?.view?.needsDisplay = true }
    }

    private func reset() {
        animator.cancel()
        began = [:]
    }
}

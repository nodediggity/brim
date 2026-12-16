import BrimCore
import Cocoa

/// A drawn chart's bars that arrived, growing from its baseline with `data` timing; with Reduce Motion they fade in at
/// their height with `live` timing instead.
@MainActor
final class BarRise {
    /// How much of a bar to draw now.
    struct Drawn: Equatable {
        let height: Double
        let opacity: Double
    }

    private(set) var rising: Set<String> = []
    private let animator = ProgressAnimator()
    private var fades = false

    func drawn(_ key: String) -> Drawn {
        guard rising.contains(key) else { return Drawn(height: 1, opacity: 1) }
        return fades ? Drawn(height: 1, opacity: animator.progress) : Drawn(height: animator.progress, opacity: 1)
    }

    /// `view` is redrawn at each step.
    func rise(_ keys: Set<String>, on view: NSView, with motion: MotionPlayer) {
        reset()
        let fades = motion.timing(of: .data) == nil
        let kind: Motion = fades ? .live : .data
        guard !keys.isEmpty, motion.animates(view, as: kind), let timing = motion.timing(of: kind) else { return }
        (rising, self.fades) = (keys, fades)
        animator.run(on: view, timing) { [weak view] _ in view?.needsDisplay = true }
    }

    /// Draws every bar whole.
    func reset() {
        animator.stop()
        rising = []
    }
}

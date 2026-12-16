import BrimCore
import Cocoa

/// Moves a window's frame along a timing, a step at a time, until it ends or is stopped, holding the window weakly.
/// AppKit's own frame animation keeps the window until it ends and can't be stopped, so a size set at once during one
/// would be overridden.
@MainActor
final class WindowFrameAnimator {
    private var timer: Timer?

    func animate(_ window: NSWindow, to frame: NSRect, _ timing: Motion.Timing) {
        stop()
        let start = window.frame
        let began = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self, weak window] _ in
            MainActor.assumeIsolated {
                guard let self, let window else { return }
                let elapsed = CACurrentMediaTime() - began
                let progress = timing.progress(after: elapsed)
                window.setFrame(Self.frame(from: start, to: frame, progress), display: true)
                if elapsed >= timing.length { self.stop() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Measured from the top, so a window hanging from the menu bar keeps its top edge to the point.
    private static func frame(from start: NSRect, to end: NSRect, _ progress: Double) -> NSRect {
        guard progress < 1 else { return end }
        func between(_ from: CGFloat, _ to: CGFloat) -> CGFloat { (from + (to - from) * progress).rounded() }
        let height = between(start.height, end.height)
        return NSRect(x: between(start.minX, end.minX), y: between(start.maxY, end.maxY) - height, width: between(start.width, end.width), height: height)
    }
}

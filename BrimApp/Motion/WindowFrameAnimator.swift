import BrimCore
import Cocoa

/// Moves a window's frame along a timing, holding the window weakly, and can be redirected or stopped where it is.
/// AppKit's own frame animation keeps the window until it ends and can't be stopped or redirected.
@MainActor
final class WindowFrameAnimator {
    private weak var window: NSWindow?
    private let progress = ProgressAnimator()
    private var start = NSRect.zero
    private var end = NSRect.zero

    var isRunning: Bool { progress.isRunning }
    var makeLink: (NSView, Any, Selector) -> CADisplayLink {
        get { progress.makeLink }
        set { progress.makeLink = newValue }
    }

    func animate(_ window: NSWindow, to frame: NSRect, _ timing: Motion.Timing) {
        progress.cancel()
        guard let view = window.contentView else {
            window.setFrame(frame, display: true)
            return
        }
        (self.window, start, end) = (window, window.frame, frame)
        progress.run(on: view, timing) { [weak self] progress in self?.step(progress) }
    }

    /// Keeps the animation going, to a new end.
    func retarget(to frame: NSRect) {
        end = frame
    }

    /// Leaves the window where it is.
    func stop() {
        progress.cancel()
    }

    private func step(_ progress: Double) {
        guard let window else { return stop() }
        window.setFrame(Self.frame(from: start, to: end, progress), display: true)
    }

    /// Measured from the top, so a window hanging from the menu bar keeps its top edge to the point.
    private static func frame(from start: NSRect, to end: NSRect, _ progress: Double) -> NSRect {
        guard progress < 1 else { return end }
        func between(_ from: CGFloat, _ to: CGFloat) -> CGFloat { (from + (to - from) * progress).rounded() }
        let height = between(start.height, end.height)
        return NSRect(
            x: between(start.minX, end.minX), y: between(start.maxY, end.maxY) - height, width: between(start.width, end.width), height: height)
    }
}

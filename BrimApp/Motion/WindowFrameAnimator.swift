import BrimCore
import Cocoa

/// Moves a window's frame along a timing, a step each frame the display draws, until it ends or is stopped, holding
/// the window weakly. AppKit's own frame animation keeps the window until it ends and can't be stopped or redirected.
/// With no display drawing, as when it sleeps, the window lands on its end once the timing's length has passed.
@MainActor
final class WindowFrameAnimator: NSObject {
    private weak var window: NSWindow?
    private var link: CADisplayLink?
    private var start = NSRect.zero
    private var end = NSRect.zero
    private var began: CFTimeInterval = 0
    private var timing = Motion.Timing(.spring, 0)
    private var landing: Task<Void, Never>?

    var isRunning: Bool { link != nil }
    var makeLink: (NSView, Any, Selector) -> CADisplayLink = { $0.displayLink(target: $1, selector: $2) }

    func animate(_ window: NSWindow, to frame: NSRect, _ timing: Motion.Timing) {
        stop()
        guard let link = window.contentView.map({ makeLink($0, self, #selector(step)) }) else {
            window.setFrame(frame, display: true)
            return
        }
        (self.window, start, end, began, self.timing) = (window, window.frame, frame, CACurrentMediaTime(), timing)
        link.add(to: .main, forMode: .common)
        self.link = link
        landing = Task { [weak self, length = timing.length] in
            try? await Task.sleep(for: .seconds(length + 0.05))
            guard !Task.isCancelled, let self else { return }
            self.window?.setFrame(self.end, display: true)
            self.stop()
        }
    }

    /// Keeps the animation going, to a new end.
    func retarget(to frame: NSRect) {
        end = frame
    }

    func stop() {
        link?.invalidate()
        link = nil
        landing?.cancel()
        landing = nil
    }

    @objc private func step() {
        guard let window else { return stop() }
        let elapsed = CACurrentMediaTime() - began
        window.setFrame(Self.frame(from: start, to: end, timing.progress(after: elapsed)), display: true)
        if elapsed >= timing.length { stop() }
    }

    /// Measured from the top, so a window hanging from the menu bar keeps its top edge to the point.
    private static func frame(from start: NSRect, to end: NSRect, _ progress: Double) -> NSRect {
        guard progress < 1 else { return end }
        func between(_ from: CGFloat, _ to: CGFloat) -> CGFloat { (from + (to - from) * progress).rounded() }
        let height = between(start.height, end.height)
        return NSRect(x: between(start.minX, end.minX), y: between(start.maxY, end.maxY) - height, width: between(start.width, end.width), height: height)
    }
}

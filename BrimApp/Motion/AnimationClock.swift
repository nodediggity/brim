import Cocoa

/// What animations run on: the time, a tick each frame a view's display draws, and a call once a delay has passed.
@MainActor
struct AnimationClock {
    var now: () -> CFTimeInterval
    /// Calls `tick` each frame `view`'s display draws, until the returned stop is called.
    var frames: (_ view: NSView, _ tick: @escaping () -> Void) -> () -> Void
    /// Calls `action` once `delay` seconds have passed, unless the returned cancel is called first.
    var after: (_ delay: TimeInterval, _ action: @escaping () -> Void) -> () -> Void

    static let system = AnimationClock(
        now: CACurrentMediaTime,
        frames: { view, tick in
            let target = DisplayLinkTarget(tick)
            let link = view.displayLink(target: target, selector: #selector(DisplayLinkTarget.fire))
            link.add(to: .main, forMode: .common)
            return { link.invalidate() }
        },
        after: { delay, action in
            let task = Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                action()
            }
            return { task.cancel() }
        })
}

/// A display link's target, which it keeps until it's invalidated.
private final class DisplayLinkTarget: NSObject {
    private let tick: () -> Void

    init(_ tick: @escaping () -> Void) {
        self.tick = tick
    }

    @objc func fire() {
        tick()
    }
}

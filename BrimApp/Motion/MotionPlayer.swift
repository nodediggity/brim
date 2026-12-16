import BrimCore
import Cocoa

/// Plays a view's entrance or exit as explicit layer animations, timed by its kind of motion. The layer takes its end
/// state at once, so what's drawn at rest, a snapshot included, is the end.
@MainActor
struct MotionPlayer {
    /// Points to move: `x` towards the trailing side, `y` up.
    struct Offset: Equatable {
        let x: CGFloat
        let y: CGFloat
    }

    enum Effect {
        case appear(from: Offset?)
        case disappear(to: Offset?)
    }

    static let opacityKey = "brim.motion.opacity"
    static let offsetKey = "brim.motion.offset"

    var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    func play(_ effect: Effect, on view: NSView, as motion: Motion, completion: (() -> Void)? = nil) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let reduceMotion = reduceMotion()
        let (appearing, offset) = switch effect {
        case let .appear(from): (true, from)
        case let .disappear(to): (false, to)
        }
        layer.opacity = appearing ? 1 : 0
        // A hidden window, such as the panel before it opens, is shown at rest.
        let isHidden = view.window.map { !$0.isVisible } ?? false
        guard let timing = motion.timing(reduceMotion: reduceMotion), !isHidden else {
            completion?()
            return
        }
        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)
        let fade = Self.animation("opacity", timing)
        fade.fromValue = appearing ? 0.0 : 1.0
        fade.toValue = appearing ? 1.0 : 0.0
        layer.add(fade, forKey: Self.opacityKey)
        if let offset, !reduceMotion {
            let flipped = view.superview?.isFlipped ?? false
            let moved = NSValue(size: CGSize(width: offset.x, height: flipped ? -offset.y : offset.y))
            let resting = NSValue(size: .zero)
            let move = Self.animation("transform.translation", timing)
            move.fromValue = appearing ? moved : resting
            move.toValue = appearing ? resting : moved
            layer.add(move, forKey: Self.offsetKey)
        }
        CATransaction.commit()
    }

    /// A picture of `view` as it's drawn, to leave while what replaces it arrives.
    static func picture(of view: NSView) -> NSView? {
        guard !view.bounds.isEmpty, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: image)
        let picture = NSImageView(frame: view.bounds)
        picture.image = NSImage(size: view.bounds.size)
        picture.image?.addRepresentation(image)
        return picture
    }

    /// Lays `picture` over `view`, held at its top left as `view` changes size, and plays it out, removing it after.
    func playExit(of picture: NSView, over view: NSView, to offset: Offset?, as motion: Motion) {
        picture.autoresizingMask = view.isFlipped ? [.maxXMargin, .maxYMargin] : [.maxXMargin, .minYMargin]
        view.addSubview(picture)
        play(.disappear(to: offset), on: picture, as: motion) { picture.removeFromSuperview() }
    }

    /// The change's timing now, none where it shouldn't animate.
    func timing(of motion: Motion) -> Motion.Timing? {
        motion.timing(reduceMotion: reduceMotion())
    }

    private static func animation(_ keyPath: String, _ timing: Motion.Timing) -> CABasicAnimation {
        switch timing.curve {
        case .spring:
            let spring = CASpringAnimation(perceptualDuration: timing.duration, bounce: 0)
            spring.keyPath = keyPath
            spring.duration = spring.settlingDuration
            return spring
        case .easeOut:
            return eased(keyPath, timing.duration, .easeOut)
        case .easeInOut:
            return eased(keyPath, timing.duration, .easeInEaseOut)
        }
    }

    private static func eased(_ keyPath: String, _ duration: Double, _ name: CAMediaTimingFunctionName) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: name)
        return animation
    }
}

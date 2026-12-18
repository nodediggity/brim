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
    /// Core Animation keeps a layer's transition under its own key.
    static let crossFadeKey = kCATransition

    var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// A hidden window, such as the panel before it opens, is shown at rest.
    var windowIsShown: (NSWindow) -> Bool = { $0.isVisible }
    var clock = AnimationClock.system

    /// `startedAt`, a time on the clock, plays it from there, as views rebuilt during it carry on. `completion` is called
    /// once it has played.
    func play(_ effect: Effect, on view: NSView, as motion: Motion, startedAt: CFTimeInterval? = nil, completion: (() -> Void)? = nil) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let reduceMotion = reduceMotion()
        let (appearing, offset) =
            switch effect {
            case .appear(let from): (true, from)
            case .disappear(let to): (false, to)
            }
        layer.opacity = appearing ? 1 : 0
        guard let timing = motion.timing(reduceMotion: reduceMotion), !isInAHiddenWindow(view) else {
            completion?()
            return
        }
        let elapsed = startedAt.map { clock.now() - $0 } ?? 0
        let fade = Self.animation("opacity", timing)
        fade.fromValue = appearing ? 0.0 : 1.0
        fade.toValue = appearing ? 1.0 : 0.0
        let begins = startedAt == nil ? 0 : layer.convertTime(CACurrentMediaTime() - elapsed, from: nil)
        fade.beginTime = begins
        layer.add(fade, forKey: Self.opacityKey)
        if let offset, !reduceMotion {
            let flipped = view.superview?.isFlipped ?? false
            let trailing: CGFloat = view.userInterfaceLayoutDirection == .rightToLeft ? -1 : 1
            let moved = NSValue(size: CGSize(width: trailing * offset.x, height: flipped ? -offset.y : offset.y))
            let resting = NSValue(size: .zero)
            let move = Self.animation("transform.translation", timing)
            move.fromValue = appearing ? moved : resting
            move.toValue = appearing ? resting : moved
            move.beginTime = begins
            layer.add(move, forKey: Self.offsetKey)
        }
        if let completion { _ = clock.after(max(0, fade.duration - elapsed), completion) }
    }

    /// Blends what `view` draws now into what it draws next.
    func crossFade(_ view: NSView, as motion: Motion) {
        view.wantsLayer = true
        guard let layer = view.layer, let timing = timing(of: motion), !isInAHiddenWindow(view) else { return }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = timing.duration
        let curve: CAMediaTimingFunctionName =
            switch timing.curve {
            case .spring: .default
            case .easeOut: .easeOut
            case .easeInOut: .easeInEaseOut
            }
        fade.timingFunction = CAMediaTimingFunction(name: curve)
        layer.add(fade, forKey: Self.crossFadeKey)
    }

    private func isInAHiddenWindow(_ view: NSView) -> Bool {
        view.window.map { !windowIsShown($0) } ?? false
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

    var reducesMotion: Bool { reduceMotion() }

    /// Whether a change of `view` of this kind animates now, so a picture for it is worth drawing.
    func animates(_ view: NSView, as motion: Motion) -> Bool {
        timing(of: motion) != nil && !isInAHiddenWindow(view)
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

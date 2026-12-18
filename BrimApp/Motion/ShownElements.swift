import BrimCore
import Cocoa

/// A view standing for one element of what's shown, known by its key across a rebuild, and easing from the value it
/// showed before where it has one. Without a key it's only drawn, as where it's part of something larger.
@MainActor
protocol ShownElement: NSView {
    var elementKey: String? { get }
    var elementValue: Double? { get }
    var entrance: ElementEntrance { get }
    /// `old` is what stood for the element before.
    func ease(_ value: EasedValue, from old: any ShownElement, with motion: MotionPlayer)
    /// Given what stood for the element before, its value unchanged, carries on what that was doing.
    func carryOn(from old: any ShownElement, with motion: MotionPlayer)
}

/// How an element arrives, and how it leaves where that isn't at once.
enum ElementEntrance: Equatable {
    /// Fades in, and goes at once.
    case fade(Motion)
    /// Fades in settling down from above, and leaves moving up.
    case reveal(Motion)

    static let revealOffset = MotionPlayer.Offset(x: 0, y: 6)
}

extension ShownElement {
    var elementValue: Double? { nil }
    var entrance: ElementEntrance { .fade(.live) }
    func ease(_ value: EasedValue, from old: any ShownElement, with motion: MotionPlayer) {}
    func carryOn(from old: any ShownElement, with motion: MotionPlayer) {}
}

/// A stack that's one element, as a status shown in one of two forms.
final class ElementStack: NSStackView, ShownElement {
    var elementKey: String?
}

/// A label that's one element, as a row's cell or a duration, which doesn't roll.
final class ElementLabel: NSTextField, ShownElement {
    var elementKey: String?
}

/// A mini spinner standing for something under way, drawn at rest.
class ElementSpinner: NSProgressIndicator, ShownElement {
    let elementKey: String?
    let entrance: ElementEntrance

    init(key: String, entrance: ElementEntrance = .fade(.live)) {
        elementKey = key
        self.entrance = entrance
        super.init(frame: .zero)
        style = .spinning
        controlSize = .mini
        isIndeterminate = true
        isDisplayedWhenStopped = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Moves what a rebuild changed: elements that weren't shown fade in, and kept ones ease to their new values.
@MainActor
enum ShownElementsMotion {
    /// The elements as they were, kept until what replaces them has eased from them, and where those that leave moving
    /// were.
    struct Shown {
        fileprivate let elements: [String: any ShownElement]
        fileprivate let leaving: [String: Leaving]
    }

    fileprivate struct Leaving {
        let frame: NSRect
        let motion: Motion
        /// The keys of the elements it's inside, with which it goes at once.
        let within: [String]
    }

    static func read(in root: NSView, motion: MotionPlayer) -> Shown {
        let elements = elements(in: root)
        let leaving = elements.compactMapValues { element -> Leaving? in
            guard case .reveal(let kind) = element.entrance, motion.animates(element, as: kind) else { return nil }
            return Leaving(frame: element.convert(element.bounds, to: root), motion: kind, within: keys(around: element, in: root))
        }
        return Shown(elements: elements, leaving: leaving)
    }

    static func play(from shown: Shown, in root: NSView, motion: MotionPlayer) {
        let elements = elements(in: root)
        let change = ShownElementsChange(from: shown.elements.mapValues(\.elementValue), to: elements.mapValues(\.elementValue))
        let appearing = change.appeared.compactMap { elements[$0] }
        // An element inside one that fades in already fades with it.
        for view in appearing where !appearing.contains(where: { $0 !== view && view.isDescendant(of: $0) }) {
            enter(view, startedAt: nil, motion: motion)
        }
        for (key, view) in elements where shown.elements[key] != nil && change.eased[key] == nil {
            guard let old = shown.elements[key] else { continue }
            // Rebuilt while it entered, it enters on from where it was.
            if let began = old.layer?.value(forKey: enteredKey) as? CFTimeInterval {
                enter(view, startedAt: began, motion: motion)
            }
            view.carryOn(from: old, with: motion)
        }
        // A picture of what leaves moving, drawn only now it's known to leave, is laid where it was.
        for key in change.gone {
            guard let leaving = shown.leaving[key], let element = shown.elements[key],
                !leaving.within.contains(where: change.gone.contains), let picture = MotionPlayer.picture(of: element)
            else { continue }
            picture.frame = leaving.frame
            motion.playExit(of: picture, over: root, to: ElementEntrance.revealOffset, as: leaving.motion)
        }
        for (key, value) in change.eased {
            guard let old = shown.elements[key] else { continue }
            elements[key]?.ease(value, from: old, with: motion)
        }
    }

    /// When an element began to enter, on the motion's clock, kept on its layer while it does.
    static let enteredKey = "brim.motion.entered"

    private static func enter(_ view: any ShownElement, startedAt: CFTimeInterval?, motion: MotionPlayer) {
        let (offset, kind): (MotionPlayer.Offset?, Motion) =
            switch view.entrance {
            case .fade(let kind): (nil, kind)
            case .reveal(let kind): (ElementEntrance.revealOffset, kind)
            }
        let began = startedAt ?? motion.clock.now()
        guard let timing = motion.timing(of: kind), motion.clock.now() - began < timing.length else { return }
        motion.play(.appear(from: offset), on: view, as: kind, startedAt: startedAt) { [weak view] in
            view?.layer?.setValue(nil, forKey: enteredKey)
        }
        view.layer?.setValue(began, forKey: enteredKey)
    }

    private static func keys(around view: NSView, in root: NSView) -> [String] {
        sequence(first: view, next: \.superview).dropFirst().prefix { $0 !== root }.compactMap { ($0 as? any ShownElement)?.elementKey }
    }

    /// Each key's first element, in drawing order.
    private static func elements(in root: NSView) -> [String: any ShownElement] {
        var elements: [String: any ShownElement] = [:]
        func visit(_ view: NSView) {
            if let element = view as? any ShownElement, let key = element.elementKey, elements[key] == nil { elements[key] = element }
            view.subviews.forEach(visit)
        }
        root.subviews.forEach(visit)
        return elements
    }
}

/// A drawn fill easing from what was drawn to its new value with `data` timing.
@MainActor
final class FillEasing {
    private let animator = ProgressAnimator()
    private var from: Double?

    /// What to draw of `target` now.
    func drawn(_ target: Double) -> Double {
        guard let from else { return target }
        return from + (target - from) * animator.progress
    }

    /// `shown` is what was drawn for the fill as it changed.
    func ease(from shown: Double, on view: NSView, with motion: MotionPlayer) {
        guard motion.animates(view, as: .data), let timing = motion.timing(of: .data) else { return }
        from = shown
        animator.clock = motion.clock
        animator.run(on: view, timing) { [weak view] _ in view?.needsDisplay = true }
    }

    /// Carries on what `old` was easing to the same fill, now drawn by `view`.
    func carryOn(_ old: FillEasing, on view: NSView) {
        guard old.animator.isRunning, let from = old.from else { return }
        let (timing, began) = (old.animator.timing, old.animator.began)
        old.animator.cancel()
        self.from = from
        animator.clock = old.animator.clock
        animator.run(on: view, timing, startedAt: began) { [weak view] _ in view?.needsDisplay = true }
    }
}

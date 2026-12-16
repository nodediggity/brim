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
}

/// A stack that's one element, as a status shown in one of two forms.
final class ElementStack: NSStackView, ShownElement {
    var elementKey: String?
}

/// A mini spinner standing for something under way, drawn at rest.
final class ElementSpinner: NSProgressIndicator, ShownElement {
    var elementKey: String?
}

/// Moves what a rebuild changed: elements that weren't shown fade in, and kept ones ease to their new values.
@MainActor
enum ShownElementsMotion {
    /// The elements as they were, kept until what replaces them has eased from them, and pictures of those that leave
    /// moving, taken while they're drawn.
    struct Shown {
        fileprivate let elements: [String: any ShownElement]
        fileprivate let leaving: [String: Leaving]
    }

    fileprivate struct Leaving {
        let picture: NSView
        let motion: Motion
        /// The keys of the elements it's inside, with which it goes at once.
        let within: [String]
    }

    static func read(in root: NSView, motion: MotionPlayer) -> Shown {
        let elements = elements(in: root)
        let leaving = elements.compactMapValues { element -> Leaving? in
            guard case let .reveal(kind) = element.entrance, motion.animates(element, as: kind),
                  let picture = MotionPlayer.picture(of: element) else { return nil }
            picture.frame = element.convert(element.bounds, to: root)
            return Leaving(picture: picture, motion: kind, within: keys(around: element, in: root))
        }
        return Shown(elements: elements, leaving: leaving)
    }

    static func play(from shown: Shown, in root: NSView, motion: MotionPlayer) {
        let elements = elements(in: root)
        let change = ShownElementsChange(from: shown.elements.mapValues(\.elementValue), to: elements.mapValues(\.elementValue))
        let appearing = change.appeared.compactMap { elements[$0] }
        // An element inside one that fades in already fades with it.
        for view in appearing where !appearing.contains(where: { $0 !== view && view.isDescendant(of: $0) }) {
            switch view.entrance {
            case let .fade(kind): motion.play(.appear(from: nil), on: view, as: kind)
            case let .reveal(kind): motion.play(.appear(from: ElementEntrance.revealOffset), on: view, as: kind)
            }
        }
        for key in change.gone {
            guard let leaving = shown.leaving[key], !leaving.within.contains(where: change.gone.contains) else { continue }
            motion.playExit(of: leaving.picture, over: root, to: ElementEntrance.revealOffset, as: leaving.motion)
        }
        for (key, value) in change.eased {
            guard let old = shown.elements[key] else { continue }
            elements[key]?.ease(value, from: old, with: motion)
        }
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

/// A drawn fill easing from its old value to its new one with `data` timing.
@MainActor
final class FillEasing {
    private let animator = ProgressAnimator()
    private var from: Double?

    /// What to draw of `target` now.
    func drawn(_ target: Double) -> Double {
        guard let from else { return target }
        return from + (target - from) * animator.progress
    }

    func ease(_ value: EasedValue, on view: NSView, with motion: MotionPlayer) {
        guard motion.animates(view, as: .data), let timing = motion.timing(of: .data) else { return }
        from = value.from
        animator.run(on: view, timing) { [weak view] _ in view?.needsDisplay = true }
    }
}

import BrimCore
import Cocoa

/// A view standing for one element of what's shown, known by its key across a rebuild, and easing from the value it
/// showed before where it has one. Without a key it's only drawn, as where it's part of something larger.
@MainActor
protocol ShownElement: NSView {
    var elementKey: String? { get }
    var elementValue: Double? { get }
    func ease(_ value: EasedValue, with motion: MotionPlayer)
}

extension ShownElement {
    var elementValue: Double? { nil }
    func ease(_ value: EasedValue, with motion: MotionPlayer) {}
}

/// Moves what a rebuild changed: elements that weren't shown fade in, and kept ones ease to their new values.
@MainActor
enum ShownElementsMotion {
    struct Shown {
        fileprivate let values: [String: Double?]
    }

    static func read(in root: NSView) -> Shown {
        Shown(values: elements(in: root).mapValues(\.elementValue))
    }

    static func play(from shown: Shown, in root: NSView, motion: MotionPlayer) {
        let elements = elements(in: root)
        let change = ShownElementsChange(from: shown.values, to: elements.mapValues(\.elementValue))
        let appearing = change.appeared.compactMap { elements[$0] }
        // An element inside one that fades in already fades with it.
        for view in appearing where !appearing.contains(where: { $0 !== view && view.isDescendant(of: $0) }) {
            motion.play(.appear(from: nil), on: view, as: .live)
        }
        for (key, value) in change.eased { elements[key]?.ease(value, with: motion) }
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

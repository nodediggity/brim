import BrimCore
import Cocoa

/// A number that rolls to its new value: up as it grows, down as it falls, the old one leaving the other way.
final class RollingNumberLabel: NSTextField, ShownElement {
    let elementKey: String?
    let elementValue: Double?

    private let wraps: Bool
    /// The roll under way: the old value as it was drawn, which way it goes and when it began, on the motion's clock.
    private var roll: (leaving: NSTextField, rise: CGFloat, began: CFTimeInterval)?

    convenience init(_ text: String, style: NSFont.TextStyle, color: NSColor = .labelColor, value: Double?, key: String?) {
        self.init(value: value, key: key, wraps: false)
        stringValue = text
        styleAsLabel(style, color: color)
    }

    /// Wrapping, it takes its width from its layout, as `PopoverLayout.wrapping` does.
    convenience init(attributed text: NSAttributedString, wraps: Bool = false, value: Double?, key: String?) {
        self.init(value: value, key: key, wraps: wraps)
        attributedStringValue = text
        if wraps {
            cell?.wraps = true
            lineBreakMode = .byWordWrapping
            maximumNumberOfLines = 0
            setContentHuggingPriority(.init(1), for: .horizontal)
            setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
    }

    private init(value: Double?, key: String?, wraps: Bool) {
        elementKey = key
        elementValue = value
        self.wraps = wraps
        super.init(frame: .zero)
        isEditable = false
        isSelectable = false
        isBordered = false
        drawsBackground = false
    }

    override func layout() {
        super.layout()
        if wraps, preferredMaxLayoutWidth != frame.width {
            preferredMaxLayoutWidth = frame.width
            invalidateIntrinsicContentSize()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func ease(_ value: EasedValue, from old: any ShownElement, with motion: MotionPlayer) {
        guard let old = old as? NSTextField, motion.animates(self, as: .data) else { return }
        play((Self.copy(of: old), value.roll == .up ? 8 : -8, motion.clock.now()), startedAt: nil, with: motion)
    }

    func carryOn(from old: any ShownElement, with motion: MotionPlayer) {
        guard let roll = (old as? RollingNumberLabel)?.roll, let timing = motion.timing(of: .data),
            motion.clock.now() - roll.began < timing.length, motion.animates(self, as: .data)
        else { return }
        play((Self.copy(of: roll.leaving), roll.rise, roll.began), startedAt: roll.began, with: motion)
    }

    /// Lays the old value where it sits, its trailing edge kept when right-aligned, and rolls it out as this rolls in.
    private func play(_ roll: (leaving: NSTextField, rise: CGFloat, began: CFTimeInterval), startedAt: CFTimeInterval?, with motion: MotionPlayer) {
        guard let superview else { return }
        let leaving = roll.leaving
        let x = alignment == .right ? frame.maxX - leaving.frame.width : frame.minX
        leaving.frame = NSRect(x: x, y: frame.minY, width: leaving.frame.width, height: leaving.frame.height)
        superview.addSubview(leaving)
        self.roll = roll
        motion.play(.disappear(to: .init(x: 0, y: roll.rise)), on: leaving, as: .data, startedAt: startedAt) { leaving.removeFromSuperview() }
        motion.play(.appear(from: .init(x: 0, y: -roll.rise)), on: self, as: .data, startedAt: startedAt)
    }

    /// The label as drawn, its size kept.
    private static func copy(of label: NSTextField) -> NSTextField {
        let copy = NSTextField(labelWithAttributedString: label.attributedStringValue)
        copy.font = label.font
        copy.textColor = label.textColor
        copy.alignment = label.alignment
        copy.cell?.wraps = label.cell?.wraps ?? false
        copy.maximumNumberOfLines = label.maximumNumberOfLines
        copy.frame.size = label.frame.size
        copy.hideFromAccessibility()
        return copy
    }
}

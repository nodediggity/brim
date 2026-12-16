import BrimCore
import Cocoa

/// A number that rolls to its new value: up as it grows, down as it falls, the old one leaving the other way.
final class RollingNumberLabel: NSTextField, ShownElement {
    let elementKey: String?
    let elementValue: Double?

    init(_ text: String, style: NSFont.TextStyle, color: NSColor = .labelColor, value: Double?, key: String?) {
        elementKey = key
        elementValue = value
        super.init(frame: .zero)
        isEditable = false
        isSelectable = false
        isBordered = false
        drawsBackground = false
        stringValue = text
        styleAsLabel(style, color: color)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func ease(_ value: EasedValue, from old: any ShownElement, with motion: MotionPlayer) {
        guard let old = old as? NSTextField, let superview, motion.animates(self, as: .data) else { return }
        let rise: CGFloat = value.roll == .up ? 8 : -8
        let leaving = NSTextField(labelWithAttributedString: old.attributedStringValue)
        leaving.font = old.font
        leaving.textColor = old.textColor
        leaving.alignment = old.alignment
        let x = alignment == .right ? frame.maxX - old.frame.width : frame.minX
        leaving.frame = NSRect(x: x, y: frame.minY, width: old.frame.width, height: old.frame.height)
        leaving.setAccessibilityElement(false)
        superview.addSubview(leaving)
        motion.play(.disappear(to: .init(x: 0, y: rise)), on: leaving, as: .data) { leaving.removeFromSuperview() }
        motion.play(.appear(from: .init(x: 0, y: -rise)), on: self, as: .data)
    }
}

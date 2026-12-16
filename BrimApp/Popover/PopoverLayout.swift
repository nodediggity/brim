import BrimCore
import Cocoa

enum PopoverLayout {
    static func column(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.arrangeAsColumn(spacing: spacing)
        return stack
    }

    static func wrapping(_ text: NSAttributedString) -> NSTextField {
        let label = WrappingLabel(wrappingLabelWithString: "")
        label.attributedStringValue = text
        label.setContentHuggingPriority(.init(1), for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    static func wrapping(_ text: String, _ style: NSFont.TextStyle, color: NSColor = .labelColor) -> NSTextField {
        wrapping(NSAttributedString(string: text, attributes: [.font: NSFont.preferredFont(forTextStyle: style), .foregroundColor: color]))
    }

    static func flexibleSpace(minimumWidth: CGFloat = 0) -> NSView {
        let space = NSView()
        space.setContentHuggingPriority(.init(1), for: .horizontal)
        if minimumWidth > 0 {
            space.widthAnchor.constraint(greaterThanOrEqualToConstant: minimumWidth).isActive = true
        }
        return space
    }
}

/// Lays its content out from the top, as a scroll view's document does.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

extension NSStackView {
    func arrangeAsColumn(spacing: CGFloat) {
        orientation = .vertical
        alignment = .leading
        self.spacing = spacing
        for view in arrangedSubviews { view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true }
    }
}

class CardView: RoundedBackgroundView, ShownElement {
    var elementKey: String?

    init(_ content: NSView, fill: NSColor = .quaternaryFill(0.5), insets: NSEdgeInsets) {
        super.init(frame: .zero)
        fillColor = fill
        cornerRadius = 12
        addPinned(content, insets: insets)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

extension NSEdgeInsets {
    init(uniform inset: CGFloat) {
        self.init(top: inset, left: inset, bottom: inset, right: inset)
    }
}

/// A label that wraps at the width it's given, so its height follows its lines.
private final class WrappingLabel: NSTextField {
    override func layout() {
        super.layout()
        if preferredMaxLayoutWidth != frame.width {
            preferredMaxLayoutWidth = frame.width
            invalidateIntrinsicContentSize()
        }
    }
}

extension NSMenu {
    static func session(_ items: [SessionMenuItem], onAction: @escaping (SessionMenuItem.Action) -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for item in items {
            if case .relaunch = item.action, !menu.items.isEmpty { menu.addItem(.separator()) }
            let menuItem = ClosureMenuItem(title: item.title) { onAction(item.action) }
            menuItem.isEnabled = item.isEnabled
            menu.addItem(menuItem)
        }
        return menu
    }
}

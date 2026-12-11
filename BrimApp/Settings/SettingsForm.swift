import Cocoa

/// A settings tab as a grouped form: sections stacked down the window, 520 points wide.
final class SettingsFormPage: NSView {
    static let width: CGFloat = 520

    init(sections: [SettingsFormSection]) {
        super.init(frame: .zero)
        let stack = NSStackView(views: sections)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 20
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        sections.forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40).isActive = true }
        addPinned(stack)
        widthAnchor.constraint(equalToConstant: Self.width).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.settingsPage.setFill()
        dirtyRect.fill()
    }
}

/// One group of rows on a rounded panel, with an optional header above it and footer below it.
final class SettingsFormSection: NSView {
    let header = NSTextField.label("", .headline)
    let footer = NSTextField(wrappingLabelWithString: "")
    private var rows: [SettingsFormRow] = []

    init(rows content: [NSView], header hasHeader: Bool = false, footer hasFooter: Bool = false) {
        super.init(frame: .zero)
        footer.font = .preferredFont(forTextStyle: .caption1)
        footer.textColor = .secondaryLabelColor
        rows = content.enumerated().map { index, row in SettingsFormRow(content: row, separated: index > 0) }
        let list = NSStackView(views: rows)
        list.orientation = .vertical
        list.spacing = 0
        rows.forEach { $0.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true }
        let panel = RoundedBackgroundView()
        panel.fillColor = .settingsPanel
        panel.cornerRadius = 10
        panel.addPinned(list)
        let parts = (hasHeader ? [header] : []) + [panel] + (hasFooter ? [footer] : [])
        let stack = NSStackView(views: parts)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        if hasHeader { stack.setCustomSpacing(10, after: header) }
        panel.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        if hasHeader { header.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 10).isActive = true }
        if hasFooter {
            footer.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 10).isActive = true
            footer.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -10).isActive = true
        }
        addPinned(stack)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The row holding `content`, which carries the line above it, so hiding the row hides its line too.
    func row(for content: NSView) -> NSView {
        rows.first { $0.content === content } ?? content
    }
}

/// A row's content inset on its panel, under a line when it isn't the first.
private final class SettingsFormRow: NSView {
    let content: NSView
    private let separated: Bool

    init(content: NSView, separated: Bool) {
        self.content = content
        self.separated = separated
        super.init(frame: .zero)
        addPinned(content, insets: NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10))
        heightAnchor.constraint(greaterThanOrEqualToConstant: 38).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        guard separated else { return }
        NSColor.settingsSeparator.setFill()
        NSRect(x: 10, y: isFlipped ? 0 : bounds.maxY - 1, width: bounds.width - 20, height: 1).fill()
    }
}

extension NSStackView {
    /// `views` side by side, vertically centred, with the space between them flexible after `leading` of them.
    static func settingsRow(_ views: [NSView], leading: Int = 1) -> NSStackView {
        let row = NSStackView(views: views)
        row.alignment = .centerY
        row.spacing = 8
        if leading < views.count { row.setCustomSpacing(16, after: views[leading - 1]) }
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        row.insertArrangedSubview(spacer, at: leading)
        return row
    }

    /// A small symbol before a caption, both in `color`: a row saying what's wrong.
    static func settingsCaption(_ text: NSTextField, symbol: String, color: NSColor) -> NSStackView {
        let icon = NSImageView(image: .symbol(symbol, pointSize: 10, weight: .regular) ?? NSImage())
        icon.contentTintColor = color
        text.font = .preferredFont(forTextStyle: .caption1)
        text.textColor = color
        text.preferredMaxLayoutWidth = SettingsFormPage.width - 80
        let row = NSStackView(views: [icon, text])
        row.spacing = 6
        return row
    }

    /// A title over a smaller secondary description, beside `control`, the text taking the row's width.
    static func settingsTitle(_ title: NSTextField, description: NSTextField, control: NSView) -> NSStackView {
        description.font = .preferredFont(forTextStyle: .subheadline)
        description.textColor = .secondaryLabelColor
        description.preferredMaxLayoutWidth = SettingsFormPage.width - 110
        let text = NSStackView(views: [title, description])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2
        text.setContentHuggingPriority(.init(1), for: .horizontal)
        // VoiceOver names the control by the title, whatever it says when read.
        control.setAccessibilityTitleUIElement(title)
        let row = NSStackView(views: [text, control])
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = 16
        return row
    }
}

extension NSColor {
    /// A grouped form's tones, as the system draws them behind and in its sections.
    static let settingsPage = designColor(light: grey(0xF8), dark: grey(0x28))
    static let settingsPanel = designColor(light: grey(0xF2), dark: grey(0x31))
    static let settingsSeparator = designColor(light: grey(0xE9), dark: grey(0x3E))

    private static func grey(_ level: CGFloat) -> NSColor {
        NSColor(srgbRed: level / 255, green: level / 255, blue: level / 255, alpha: 1)
    }
}

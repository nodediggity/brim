import BrimCore
import Cocoa

/// The Captured text panel: a dashed panel while capture is off, otherwise a card of each request's captured text.
final class CapturedTextView: NSView {
    var onOpenSettings: () -> Void = {}
    private(set) var rows: [CapturedTextRowView] = []
    private var session: Session.Key?
    private let card = InspectorCardView()
    private let off = DashedPanelView()

    init() {
        super.init(frame: .zero)
        addPinned(card)
        addPinned(off)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var isDashed: Bool { !off.isHidden }

    func display(_ viewModel: CapturedTextViewModel) {
        switch viewModel {
        case .off(let viewModel):
            off.display(viewModel, onOpenSettings: { [weak self] in self?.onOpenSettings() })
            rows = []
            card.setRows([])
            session = nil
        case .on(let viewModel):
            let expanded = viewModel.session == session ? Set(rows.filter(\.isExpanded).map(\.number)) : []
            session = viewModel.session
            rows = viewModel.rows.map { CapturedTextRowView($0, isExpanded: expanded.contains($0.number)) }
            let body: [NSView] = viewModel.emptyText.map { [PopoverLayout.wrapping($0, .callout, color: .secondaryLabelColor)] } ?? rows
            card.setRows([NSTextField.label(viewModel.title, .headline)] + body)
        }
        off.isHidden = !viewModel.isOff
        card.isHidden = viewModel.isOff
    }
}

extension CapturedTextViewModel {
    fileprivate var isOff: Bool {
        if case .off = self { return true }
        return false
    }
}

/// A request's captured text, collapsed to its number and preview until opened.
final class CapturedTextRowView: NSStackView {
    let number: String
    let disclosure = ActionButton()
    private let passages: NSStackView

    var isExpanded: Bool { disclosure.state == .on }

    init(_ row: CapturedTextViewModel.Row, isExpanded: Bool) {
        number = row.number
        var content: [NSView] = row.passages.map { Self.passage($0) }
        if let truncation = row.truncation { content.append(PopoverLayout.wrapping(truncation, .caption1, color: .secondaryLabelColor)) }
        passages = NSStackView(views: content)
        super.init(frame: .zero)
        disclosure.bezelStyle = .disclosure
        disclosure.setButtonType(.pushOnPushOff)
        disclosure.title = ""
        disclosure.state = isExpanded ? .on : .off
        disclosure.setAccessibilityLabel(row.accessibilityLabel)
        disclosure.onPress = { [weak self] in self?.showPassages() }
        let label = NSTextField.label(row.number, .callout)
        label.font = .textStyle(.callout, weight: .semibold)
        let preview = NSTextField.label(row.preview, .callout, color: .secondaryLabelColor)
        for view in [label, preview] { view.hideFromAccessibility() }
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        let header = NSStackView(views: [disclosure, label, preview])
        header.spacing = 6
        header.alignment = .centerY
        passages.orientation = .vertical
        passages.alignment = .leading
        passages.spacing = 8
        passages.edgeInsets = NSEdgeInsets(top: 4, left: 20, bottom: 4, right: 0)
        for view in content { view.widthAnchor.constraint(equalTo: passages.widthAnchor, constant: -20).isActive = true }
        orientation = .vertical
        alignment = .leading
        spacing = 4
        for view in [header, passages] {
            addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
        showPassages()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func showPassages() {
        passages.isHidden = !isExpanded
    }

    private static func passage(_ passage: CapturedTextViewModel.Passage) -> NSView {
        let text = PopoverLayout.wrapping(passage.text, .callout)
        text.isSelectable = true
        let block = RoundedBackgroundView()
        block.fillColor = .quaternaryFill(0.5)
        block.cornerRadius = 6
        block.addPinned(text, insets: NSEdgeInsets(uniform: 8))
        let stack = NSStackView(views: [NSTextField.label(passage.title, .caption1, color: .secondaryLabelColor), block])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 3
        block.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return stack
    }
}

/// The panel shown while capture is off: an outline dashed 5 on 4, not a card.
private final class DashedPanelView: NSView {
    private let stack = NSStackView()

    init() {
        super.init(frame: .zero)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        addPinned(stack, insets: NSEdgeInsets(uniform: 22))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: CapturedTextViewModel.Off, onOpenSettings: @escaping () -> Void) {
        let icon = NSImageView(image: .symbol("eye.slash", pointSize: 20, weight: .regular) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        icon.hideFromAccessibility()
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        let message = PopoverLayout.wrapping(
            NSAttributedString(
                string: viewModel.message,
                attributes: [
                    .font: NSFont.preferredFont(forTextStyle: .callout), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: centred,
                ]))
        let link = ActionButton(title: viewModel.openSettingsTitle, onPress: onOpenSettings)
        link.isBordered = false
        link.contentTintColor = .linkColor
        link.font = .preferredFont(forTextStyle: .callout)
        for view in stack.arrangedSubviews { view.removeFromSuperview() }
        for view in [icon, NSTextField.label(viewModel.title, .headline), message, link] { stack.addArrangedSubview(view) }
        message.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor).isActive = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14)
        outline.lineWidth = 1
        outline.setLineDash([5, 4], count: 2, phase: 0)
        NSColor.secondaryLabelColor.withAlphaComponent(0.5).setStroke()
        outline.stroke()
    }
}

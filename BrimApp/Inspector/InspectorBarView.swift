import BrimCore
import Cocoa

/// The inspector's bar in the grown popover: Back, the session, its fill, and the Tokens/Timing switch.
final class InspectorBarView: NSView {
    var onBack: () -> Void = {}
    var onView: (InspectorView) -> Void = { _ in }

    let back = ActionButton(title: "")
    let viewSwitch = NSSegmentedControl()
    private let row = NSStackView()
    private static let views: [InspectorView] = [.tokens, .timing]

    init() {
        super.init(frame: .zero)
        back.onPress = { [weak self] in self?.onBack() }
        back.isBordered = false
        back.image = .symbol("chevron.left", pointSize: 13, weight: .semibold)
        back.imagePosition = .imageOnly
        back.widthAnchor.constraint(equalToConstant: 24).isActive = true
        back.heightAnchor.constraint(equalToConstant: 24).isActive = true
        viewSwitch.segmentCount = Self.views.count
        viewSwitch.trackingMode = .selectOne
        viewSwitch.target = self
        viewSwitch.action = #selector(switchView)
        viewSwitch.setContentHuggingPriority(.required, for: .horizontal)
        row.spacing = 12
        row.alignment = .centerY
        row.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        addPinned(row)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ header: InspectorHeaderViewModel, view: InspectorView) {
        back.toolTip = header.backToolTip
        back.setAccessibilityLabel(header.backTitle)
        viewSwitch.setLabel(header.tokensTitle, forSegment: 0)
        viewSwitch.setLabel(header.timingTitle, forSegment: 1)
        viewSwitch.selectedSegment = Self.views.firstIndex(of: view) ?? 0
        viewSwitch.setAccessibilityLabel(header.viewTitle)
        row.setViews([back, AvatarView(header.avatar, size: 26), Self.titles(header), .flexibleSpace(), Self.fill(header.fill), viewSwitch], in: .leading)
    }

    @objc private func switchView() {
        onView(Self.views[viewSwitch.selectedSegment])
    }

    private static func titles(_ header: InspectorHeaderViewModel) -> NSView {
        let titles = NSStackView(views: [
            NSTextField.label(header.title, .headline), NSTextField.label(header.subtitle, .caption1, color: .secondaryLabelColor),
        ])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 1
        return titles
    }

    private static func fill(_ fill: InspectorHeaderViewModel.Fill) -> NSView {
        let glyph = NSImageView(image: MenuBarGlyphImage.make(fill.glyph))
        let counts = NSTextField.label(fill.counts, .headline, color: .bar(fill.level))
        counts.font = .monospacedDigits(.headline, weight: .bold)
        counts.setContentCompressionResistancePriority(.required, for: .horizontal)
        let view = InspectorRowView([glyph, counts], accessibilityLabel: fill.accessibilityLabel)
        view.spacing = 6
        view.toolTip = fill.toolTip
        return view
    }
}

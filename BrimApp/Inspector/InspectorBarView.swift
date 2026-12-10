import BrimCore
import Cocoa

/// The inspector's bar in the grown popover: Back, the session, its fill, the Tokens/Timing switch, and Open in Window.
final class InspectorBarView: NSView {
    var onBack: () -> Void = {}
    var onOpenInWindow: () -> Void = {}

    let back = ActionButton(title: "")
    let viewSwitch = InspectorViewSwitch()
    let openInWindow = ActionButton(title: "")
    private let row = NSStackView()

    init() {
        super.init(frame: .zero)
        back.onPress = { [weak self] in self?.onBack() }
        back.isBordered = false
        back.image = .symbol("chevron.left", pointSize: 13, weight: .semibold)
        back.imagePosition = .imageOnly
        back.widthAnchor.constraint(equalToConstant: 24).isActive = true
        back.heightAnchor.constraint(equalToConstant: 24).isActive = true
        openInWindow.onPress = { [weak self] in self?.onOpenInWindow() }
        openInWindow.bezelStyle = .push
        openInWindow.image = .symbol("macwindow.on.rectangle", pointSize: 13, weight: .regular)
        openInWindow.imagePosition = .imageOnly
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
        openInWindow.toolTip = header.openInWindowToolTip
        openInWindow.setAccessibilityLabel(header.openInWindowTitle)
        viewSwitch.display(header, view: view)
        row.setViews(
            [back, AvatarView(header.avatar, size: 26), Self.titles(header), PopoverLayout.flexibleSpace(), InspectorFillView.make(header.fill), viewSwitch, openInWindow],
            in: .leading)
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
}

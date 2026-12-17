import BrimCore
import Cocoa

/// The inspector's bar in the grown popover: Back, the session, its fill, the Tokens/Timing switch, Compare…, Export and
/// Open in Window.
final class InspectorBarView: NSView {
    var onBack: () -> Void = {}
    var onCompare: () -> Void = {}
    var onExport: () -> Void = {}
    var onOpenInWindow: () -> Void = {}

    let back = ActionButton.paneBack()
    let viewSwitch = InspectorViewSwitch()
    let compare = ActionButton(title: "")
    let export = ActionButton.share()
    let openInWindow = ActionButton.openInWindow()
    var motion = MotionPlayer()
    private let row = NSStackView()
    private var shownSession: Session.Key?

    init() {
        super.init(frame: .zero)
        back.onPress = { [weak self] in self?.onBack() }
        compare.onPress = { [weak self] in self?.onCompare() }
        compare.bezelStyle = .push
        export.onPress = { [weak self] in self?.onExport() }
        openInWindow.onPress = { [weak self] in self?.onOpenInWindow() }
        row.spacing = 12
        row.alignment = .centerY
        row.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        addPinned(row)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The fill's counts roll as `session`, the one shown, updates.
    func display(_ header: InspectorHeaderViewModel, view: InspectorView, canCompare: Bool, session: Session.Key) {
        back.toolTip = header.backToolTip
        back.setAccessibilityLabel(header.backTitle)
        compare.title = header.compareTitle
        compare.toolTip = header.compareToolTip
        compare.isEnabled = canCompare
        export.toolTip = header.exportToolTip
        export.setAccessibilityLabel(header.exportTitle)
        openInWindow.toolTip = header.openInWindowToolTip
        openInWindow.setAccessibilityLabel(header.openInWindowTitle)
        viewSwitch.display(header, view: view)
        let elements = shownSession == session ? ShownElementsMotion.read(in: row, motion: motion) : nil
        row.setViews(
            [
                back, AvatarView(header.avatar, size: 26), Self.titles(header), PopoverLayout.flexibleSpace(), InspectorFillView.make(header.fill),
                viewSwitch, compare, export, openInWindow,
            ],
            in: .leading)
        if let elements {
            row.layoutSubtreeIfNeeded()
            ShownElementsMotion.play(from: elements, in: row, motion: motion)
        }
        shownSession = session
    }

    /// What's displayed next comes in without moving, as on a first showing.
    func forget() {
        shownSession = nil
    }

    private static func titles(_ header: InspectorHeaderViewModel) -> NSView {
        .barTitles(header.title, header.subtitle)
    }
}

extension NSView {
    /// A pane bar's title over its subtitle.
    static func barTitles(_ title: String, _ subtitle: String) -> NSView {
        let titles = NSStackView(views: [NSTextField.label(title, .headline), NSTextField.label(subtitle, .caption1, color: .secondaryLabelColor)])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 1
        return titles
    }
}

extension ActionButton {
    /// A pane bar's Back: a borderless chevron, 24 square.
    static func paneBack() -> ActionButton {
        let back = ActionButton(title: "")
        back.isBordered = false
        back.image = .symbol("chevron.left", pointSize: 13, weight: .semibold)
        back.imagePosition = .imageOnly
        back.widthAnchor.constraint(equalToConstant: 24).isActive = true
        back.heightAnchor.constraint(equalToConstant: 24).isActive = true
        return back
    }

    /// Export: a push button showing the share icon.
    static func share() -> ActionButton {
        let button = ActionButton(title: "")
        button.bezelStyle = .push
        button.image = .symbol("square.and.arrow.up", pointSize: 13, weight: .regular)
        button.imagePosition = .imageOnly
        return button
    }

    /// A pane bar's Open in Window: a push button showing a window over a rectangle.
    static func openInWindow() -> ActionButton {
        let button = ActionButton(title: "")
        button.bezelStyle = .push
        button.image = .symbol("macwindow.on.rectangle", pointSize: 13, weight: .regular)
        button.imagePosition = .imageOnly
        return button
    }
}

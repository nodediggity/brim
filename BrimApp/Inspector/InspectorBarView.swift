import BrimCore
import Cocoa

/// The inspector's bar in the grown popover: Back, the session, its fill, the Tokens/Timing switch, Compare…, Export and
/// Open in Window.
final class InspectorBarView: PaneBarView {
    let viewSwitch = InspectorViewSwitch()
    let compare = ActionButton(title: "")
    let export = ActionButton.share()
    var motion = MotionPlayer()
    private var shownSession: Session.Key?

    override init() {
        super.init()
        compare.bezelStyle = .push
    }

    /// The fill's counts roll as the session shown updates.
    func display(_ pane: InspectorPaneViewModel) {
        let (header, session) = (pane.header, pane.content.session)
        compare.title = header.compareTitle
        compare.toolTip = header.compareToolTip
        compare.isEnabled = pane.canCompare
        export.toolTip = header.exportToolTip
        export.setAccessibilityLabel(header.exportTitle)
        viewSwitch.display(header, view: pane.content.chart.view)
        let elements = shownSession == session ? ShownElementsMotion.read(in: row, motion: motion) : nil
        show(
            [
                AvatarView(header.avatar, size: 26), Self.titles(header), PopoverLayout.flexibleSpace(), InspectorFillView.make(header.fill),
                viewSwitch, compare, export,
            ],
            backTitle: header.backTitle, backToolTip: header.backToolTip, openTitle: header.openInWindowTitle,
            openToolTip: header.openInWindowToolTip)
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

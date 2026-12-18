import BrimCore
import Cocoa

/// The one inspector window: the session's title and subtitle, its fill, the Tokens/Timing switch, Compare… and Export in
/// the toolbar, and the content, or what to do without a session.
final class InspectorWindowController: PaneWindowController, InspectorWindowView {
    let content = InspectorContentStack()
    let placeholder = InspectorPlaceholderView()
    let viewSwitch = InspectorViewSwitch()
    let compare = ActionButton(title: "")
    let export = ActionButton.share()
    var motion = MotionPlayer()
    private lazy var scrollView = PaneScrollView(content)
    let fill = NSStackView()
    private var shownSession: Session.Key?
    private let toolbarItems = InspectorToolbarItems()

    init() {
        super.init(frameName: "Inspector", minimumHeight: 640)
        guard let window else { return }
        window.toolbarStyle = .unified
        let body = NSView()
        body.addPinned(scrollView)
        body.addPinned(placeholder)
        window.contentView = body
        toolbarItems.fill = fill
        toolbarItems.viewSwitch = viewSwitch
        compare.bezelStyle = .push
        toolbarItems.compare = compare
        toolbarItems.export = export
        let toolbar = NSToolbar(identifier: "Inspector")
        toolbar.delegate = toolbarItems
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: InspectorWindowViewModel) {
        switch viewModel {
        case .session(let inspector):
            window?.title = inspector.header.title
            window?.subtitle = inspector.header.windowSubtitle
            // The fill's counts roll as the session shown updates.
            let elements = shownSession == inspector.content.session ? ShownElementsMotion.read(in: fill, motion: motion) : nil
            fill.setViews([InspectorFillView.make(inspector.header.fill)], in: .leading)
            if let elements {
                fill.layoutSubtreeIfNeeded()
                ShownElementsMotion.play(from: elements, in: fill, motion: motion)
            }
            shownSession = inspector.content.session
            viewSwitch.display(inspector.header, view: inspector.content.chart.view)
            compare.title = inspector.header.compareTitle
            compare.toolTip = inspector.header.compareToolTip
            compare.isEnabled = inspector.canCompare
            export.toolTip = inspector.header.exportToolTip
            export.setAccessibilityLabel(inspector.header.exportTitle)
            toolbarItems.name(window?.toolbar?.items ?? [], header: inspector.header)
            content.display(inspector.content)
        case .empty(let empty):
            window?.title = empty.windowTitle
            window?.subtitle = ""
            placeholder.display(empty)
            shownSession = nil
            content.forget()
        }
        let isEmpty = if case .empty = viewModel { true } else { false }
        scrollView.isHidden = isEmpty
        placeholder.isHidden = !isEmpty
        for item in window?.toolbar?.items ?? [] { item.isHidden = isEmpty }
    }
}

/// The toolbar's items: the session's fill, the view switch, Compare… and Export, at the trailing end.
private final class InspectorToolbarItems: NSObject, NSToolbarDelegate {
    var fill: NSView?
    var viewSwitch: NSView?
    var compare: NSView?
    var export: NSView?
    private static let fillItem = NSToolbarItem.Identifier("fill")
    private static let viewItem = NSToolbarItem.Identifier("view")
    private static let compareItem = NSToolbarItem.Identifier("compare")
    private static let exportItem = NSToolbarItem.Identifier("export")

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.fillItem, Self.viewItem, Self.compareItem, Self.exportItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    /// Named as the toolbar's overflow menu shows them.
    func name(_ items: [NSToolbarItem], header: InspectorHeaderViewModel) {
        for item in items {
            switch item.itemIdentifier {
            case Self.fillItem: item.label = header.fillTitle
            case Self.viewItem: item.label = header.viewTitle
            case Self.compareItem: item.label = header.compareTitle
            case Self.exportItem: item.label = header.exportTitle
            default: break
            }
        }
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool)
        -> NSToolbarItem?
    {
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.view =
            switch identifier {
            case Self.fillItem: fill
            case Self.viewItem: viewSwitch
            case Self.compareItem: compare
            case Self.exportItem: export
            default: nil
            }
        return item
    }
}

/// What to do without a session: an icon, a title and a line, centred.
final class InspectorPlaceholderView: NSView {
    private let title = NSTextField.label("", .title2)
    private let text = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(frame: .zero)
        let icon = NSImageView(image: .symbol("rectangle.bottomhalf.filled", pointSize: 40, weight: .regular) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        icon.hideFromAccessibility()
        title.font = .textStyle(.title2, weight: .bold)
        text.font = .preferredFont(forTextStyle: .body)
        text.textColor = .secondaryLabelColor
        text.alignment = .center
        text.preferredMaxLayoutWidth = 420
        let stack = NSStackView(views: [icon, title, text])
        stack.orientation = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor), stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -40),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 40),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: InspectorPlaceholderViewModel) {
        title.stringValue = viewModel.title
        text.stringValue = viewModel.text
    }
}

import BrimCore
import Cocoa

/// The one inspector window, beside the Simulator: the session's title and subtitle, its fill, the Tokens/Timing switch
/// and Compare… in the toolbar, and the content, or what to do without a session. It keeps its frame across launches.
final class InspectorWindowController: NSWindowController, NSWindowDelegate, InspectorWindowView {
    let content = InspectorContentStack()
    let placeholder = InspectorPlaceholderView()
    let viewSwitch = InspectorViewSwitch()
    let compare = ActionButton(title: "")
    var onWillShow: () -> Void = {}
    /// Presents what changed while the window shows.
    var refresh: () -> Void = {}
    private lazy var scrollView = PaneScrollView(content)
    private let fill = NSStackView()
    private let toolbarItems = InspectorToolbarItems()

    static let frameName = "Inspector"

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1040, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 860, height: 640)
        window.toolbarStyle = .unified
        super.init(window: window)
        let body = NSView()
        body.addPinned(scrollView)
        body.addPinned(placeholder)
        window.contentView = body
        toolbarItems.fill = fill
        toolbarItems.viewSwitch = viewSwitch
        compare.bezelStyle = .push
        toolbarItems.compare = compare
        let toolbar = NSToolbar(identifier: "Inspector")
        toolbar.delegate = toolbarItems
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The frame's name is held only while the window shows, since AppKit lets one window at a time hold it.
    override func showWindow(_ sender: Any?) {
        onWillShow()
        if let window, window.frameAutosaveName.isEmpty {
            if !window.setFrameUsingName(Self.frameName) { window.center() }
            window.setFrameAutosaveName(Self.frameName)
        }
        super.showWindow(sender)
    }

    func windowWillClose(_ notification: Notification) {
        window?.setFrameAutosaveName("")
    }

    func display(_ viewModel: InspectorWindowViewModel) {
        switch viewModel {
        case let .session(inspector):
            window?.title = inspector.header.title
            window?.subtitle = inspector.header.windowSubtitle
            fill.setViews([InspectorFillView.make(inspector.header.fill)], in: .leading)
            viewSwitch.display(inspector.header, view: inspector.view)
            compare.title = inspector.header.compareTitle
            compare.toolTip = inspector.header.compareToolTip
            compare.isEnabled = inspector.canCompare
            toolbarItems.name(
                window?.toolbar?.items ?? [], fill: inspector.header.fillTitle, view: inspector.header.viewTitle, compare: inspector.header.compareTitle)
            content.display(inspector.content)
        case let .empty(empty):
            window?.title = empty.windowTitle
            window?.subtitle = ""
            placeholder.display(empty)
        }
        let isEmpty = if case .empty = viewModel { true } else { false }
        scrollView.isHidden = isEmpty
        placeholder.isHidden = !isEmpty
        for item in window?.toolbar?.items ?? [] { item.isHidden = isEmpty }
    }
}

/// The toolbar's items: the session's fill, the view switch and Compare…, at the trailing end.
private final class InspectorToolbarItems: NSObject, NSToolbarDelegate {
    var fill: NSView?
    var viewSwitch: NSView?
    var compare: NSView?
    private static let fillItem = NSToolbarItem.Identifier("fill")
    private static let viewItem = NSToolbarItem.Identifier("view")
    private static let compareItem = NSToolbarItem.Identifier("compare")

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.fillItem, Self.viewItem, Self.compareItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    /// Named as the toolbar's overflow menu shows them.
    func name(_ items: [NSToolbarItem], fill: String, view: String, compare: String) {
        for item in items {
            switch item.itemIdentifier {
            case Self.fillItem: item.label = fill
            case Self.viewItem: item.label = view
            case Self.compareItem: item.label = compare
            default: break
            }
        }
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.view = switch identifier {
        case Self.fillItem: fill
        case Self.viewItem: viewSwitch
        default: compare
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

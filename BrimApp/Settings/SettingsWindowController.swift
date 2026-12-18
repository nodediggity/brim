import BrimCore
import Cocoa

/// The Settings window: three toolbar tabs, the window fitting the one shown.
final class SettingsWindowController: NSWindowController, NSWindowDelegate, SettingsView {
    let tabs = SettingsTabViewController()
    let budget = BudgetSettingsView()
    let sources = SourcesSettingsView()
    let data = DataSettingsView()
    var onWillShow: () -> Void = {}
    /// Puts the window on screen in front, with Brim active, as it has no Dock icon.
    var orderFront: (NSWindow) -> Void = AppDependencies.orderFrontActive
    private(set) var isShown = false
    private var shownBefore = false

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsFormPage.width, height: 300), styleMask: [.titled, .closable], backing: .buffered,
            defer: true)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        tabs.tabStyle = .toolbar
        for (view, symbol) in [(budget, "gauge.with.dots.needle.67percent"), (sources, "antenna.radiowaves.left.and.right"), (data, "hand.raised")]
            as [(NSView, String)]
        {
            let controller = NSViewController()
            controller.view = view
            let item = NSTabViewItem(viewController: controller)
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }
        window.contentViewController = tabs
        window.delegate = self
        data.confirm = { [weak self] confirmation, confirmed in self?.ask(confirmation, then: confirmed) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func showSources() {
        tabs.selectedTabViewItemIndex = 1
    }

    func showPrivacy() {
        tabs.selectedTabViewItemIndex = 2
    }

    /// Centred the first time; later it opens where the user left it, on the tab they left.
    override func showWindow(_ sender: Any?) {
        onWillShow()
        guard let window else { return }
        if !shownBefore { window.center() }
        shownBefore = true
        isShown = true
        orderFront(window)
    }

    func windowWillClose(_ notification: Notification) {
        isShown = false
    }

    func display(_ viewModel: SettingsViewModel) {
        for (item, title) in zip(tabs.tabViewItems, viewModel.tabTitles) {
            item.label = title
            item.viewController?.title = title
        }
        budget.display(viewModel.budget)
        sources.display(viewModel.sources)
        data.display(viewModel.data)
        tabs.showTitle()
        tabs.fitWindow()
    }

    private func ask(_ confirmation: SettingsViewModel.Confirmation, then confirmed: @escaping () -> Void) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = confirmation.title
        alert.informativeText = confirmation.message
        alert.addButton(withTitle: confirmation.deleteTitle).hasDestructiveAction = true
        alert.addButton(withTitle: confirmation.cancelTitle)
        let handle: (NSApplication.ModalResponse) -> Void = { if $0 == .alertFirstButtonReturn { confirmed() } }
        if let window, window.isVisible {
            alert.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(alert.runModal())
        }
    }
}

/// Fits the window to each tab as it's shown.
final class SettingsTabViewController: NSTabViewController {
    var onSelect: () -> Void = {}

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        onSelect()
        showTitle()
        fitWindow()
    }

    /// Titled with the tab shown, as macOS titles a settings window and VoiceOver names it.
    func showTitle() {
        view.window?.title = tabView.selectedTabViewItem?.label ?? ""
    }

    func fitWindow() {
        guard let window = view.window, let content = tabView.selectedTabViewItem?.viewController?.view else { return }
        content.layoutSubtreeIfNeeded()
        let size = NSSize(width: SettingsFormPage.width, height: content.fittingSize.height)
        let frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        let top = window.frame.maxY
        window.setFrame(
            NSRect(x: window.frame.minX, y: top - frame.height, width: frame.width, height: frame.height), display: true, animate: window.isVisible)
    }
}

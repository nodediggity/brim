import BrimCore
import Cocoa

/// The Settings window: three toolbar tabs, the window fitting the one shown.
final class SettingsWindowController: NSWindowController, SettingsView {
    let tabs = SettingsTabViewController()
    let budget = BudgetSettingsView()
    let sources = SourcesSettingsView()
    let data = DataSettingsView()
    var onWillShow: () -> Void = {}
    private var shownBefore = false

    var onWarningChange: (Int) -> Void {
        get { budget.onWarningChange }
        set { budget.onWarningChange = newValue }
    }
    var onCriticalChange: (Int) -> Void {
        get { budget.onCriticalChange }
        set { budget.onCriticalChange = newValue }
    }
    var onRestoreDefaults: () -> Void {
        get { budget.onRestoreDefaults }
        set { budget.onRestoreDefaults = newValue }
    }
    var onLogSourceEnabled: (Bool) -> Void {
        get { sources.onLogSourceEnabled }
        set { sources.onLogSourceEnabled = newValue }
    }
    var onApplyPredicate: (String) -> Void {
        get { sources.onApplyPredicate }
        set { sources.onApplyPredicate = newValue }
    }
    var onUseDefault: () -> Void {
        get { sources.onUseDefault }
        set { sources.onUseDefault = newValue }
    }
    var onRetentionDays: (Int) -> Void {
        get { data.onRetentionDays }
        set { data.onRetentionDays = newValue }
    }
    var onShowStore: () -> Void {
        get { data.onShowStore }
        set { data.onShowStore = newValue }
    }
    var onDeleteAll: () -> Void {
        get { data.onDeleteAll }
        set { data.onDeleteAll = newValue }
    }

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: SettingsFormPage.width, height: 300), styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        tabs.tabStyle = .toolbar
        for (view, symbol) in [(budget, "gauge.with.dots.needle.67percent"), (sources, "antenna.radiowaves.left.and.right"), (data, "hand.raised")] as [(NSView, String)] {
            let controller = NSViewController()
            controller.view = view
            let item = NSTabViewItem(viewController: controller)
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }
        window.contentViewController = tabs
        data.confirm = { [weak self] confirmation, confirmed in self?.ask(confirmation, then: confirmed) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Centred the first time; later it opens where the user left it, on the tab they left.
    override func showWindow(_ sender: Any?) {
        onWillShow()
        if !shownBefore { window?.center() }
        shownBefore = true
        super.showWindow(sender)
    }

    func display(_ viewModel: SettingsViewModel) {
        for (item, title) in zip(tabs.tabViewItems, viewModel.tabTitles) {
            item.label = title
            item.viewController?.title = title
        }
        budget.display(viewModel.budget)
        sources.display(viewModel.sources)
        data.display(viewModel.data)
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
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        fitWindow()
    }

    func fitWindow() {
        guard let window = view.window, let content = tabViewItems[safe: selectedTabViewItemIndex]?.viewController?.view else { return }
        content.layoutSubtreeIfNeeded()
        let size = NSSize(width: SettingsFormPage.width, height: content.fittingSize.height)
        let frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        let top = window.frame.maxY
        window.setFrame(NSRect(x: window.frame.minX, y: top - frame.height, width: frame.width, height: frame.height), display: true, animate: window.isVisible)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

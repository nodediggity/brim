import BrimCore
import Cocoa

/// Builds the Settings window, its actions going to the tracking, the notifier and the predicate's editor. It's presented
/// as it's shown and after each change; the notifications permission is read again as it's shown and as a tab is chosen,
/// since the user can change it in System Settings at any time.
@MainActor
enum SettingsComposer {
    static func window(tracking: Tracking, notifier: AlertNotifier, dependencies: AppDependencies, locale: Locale = .current)
        -> SettingsWindowController
    {
        let window = SettingsWindowController()
        window.orderFront = dependencies.orderFront
        let adapter = SettingsPresentationAdapter(
            tracking: tracking, notifier: notifier, check: dependencies.checkPredicate,
            presenter: SettingsPresenter(
                view: WeakSettingsView(window), storeDirectory: dependencies.storeDirectory, home: .homeDirectory, locale: locale))

        window.onWillShow = {
            adapter.present()
            adapter.readNotificationAuthorization()
        }
        window.tabs.onSelect = { adapter.readNotificationAuthorization() }
        notifier.onAuthorizationChange = { [weak adapter] in adapter?.present() }
        window.budget.onWarningChange = { percent in adapter.update { $0.setWarning(percent) } }
        window.budget.onCriticalChange = { percent in adapter.update { $0.setCritical(percent) } }
        window.budget.onRestoreDefaults = { adapter.update { $0.restoreDefaultThresholds() } }
        window.budget.onNotificationsEnabled = { enabled in adapter.setNotificationsEnabled(enabled) }
        window.sources.onLogSourceEnabled = { enabled in adapter.update { $0.setLogSourceEnabled(enabled) } }
        window.sources.onProbeSourceEnabled = { enabled in adapter.update { $0.setProbeSourceEnabled(enabled) } }
        window.sources.onApplyPredicate = { text in adapter.applyPredicate(text) }
        window.sources.onUseDefault = { adapter.editor.useDefault() }
        window.data.onRetentionDays = { days in adapter.update { $0.setRetentionDays(days) } }
        window.data.onCaptureText = { enabled in adapter.update { $0.setCaptureText(enabled) } }
        window.data.onShowStore = { [storeDirectory = dependencies.storeDirectory, reveal = dependencies.revealInFinder] in reveal(storeDirectory) }
        window.data.onDeleteAll = { adapter.deleteAllData() }
        return window
    }
}

/// Presents what the window shows from the tracking and the editor, after each change either makes.
@MainActor
private final class SettingsPresentationAdapter {
    private(set) lazy var editor = LogPredicateEditor(
        check: check,
        apply: { [weak self] text in self?.update { $0.setPredicateOverride(text) } },
        changed: { [weak self] in self?.present() })
    private weak var tracking: Tracking?
    private weak var notifier: AlertNotifier?
    private let check: @MainActor (String) async throws(CancellationError) -> LogPredicateChecker.Outcome
    private let presenter: SettingsPresenter

    init(
        tracking: Tracking, notifier: AlertNotifier,
        check: @escaping @MainActor (String) async throws(CancellationError) -> LogPredicateChecker.Outcome,
        presenter: SettingsPresenter
    ) {
        self.tracking = tracking
        self.notifier = notifier
        self.check = check
        self.presenter = presenter
    }

    func update(_ change: (inout Settings) -> Void) {
        tracking?.updateSettings(change)
        present()
    }

    // The tasks below run at once, so work whose dependencies answer at once is done before they return.

    /// The task ends once the predicate is checked and applied, or turned down.
    @discardableResult
    func applyPredicate(_ text: String) -> Task<Void, Never> {
        Task.immediate { await editor.apply(text) }
    }

    /// Turning them on asks for permission while the user hasn't decided; the task ends with the asking.
    @discardableResult
    func setNotificationsEnabled(_ enabled: Bool) -> Task<Void, Never>? {
        update { $0.setNotificationsEnabled(enabled) }
        guard enabled else { return nil }
        return Task.immediate { [weak self] in
            await self?.notifier?.requestAuthorization()
            self?.present()
        }
    }

    @discardableResult
    func readNotificationAuthorization() -> Task<Void, Never> {
        Task.immediate { [weak self] in
            await self?.notifier?.refreshAuthorization()
            self?.present()
        }
    }

    func deleteAllData() {
        tracking?.deleteAllData()
        present()
    }

    func present() {
        guard let tracking else { return }
        presenter.present(
            settings: tracking.settings, notificationAuthorization: notifier?.authorization, isChecking: editor.isChecking,
            predicateProblem: editor.problem, restored: tracking.restored)
    }
}

/// Lets the presenter reach the window without keeping it, since the window keeps the presenter through its actions.
@MainActor
private final class WeakSettingsView: SettingsView {
    private weak var view: (any SettingsView)?

    init(_ view: any SettingsView) {
        self.view = view
    }

    func display(_ viewModel: SettingsViewModel) {
        view?.display(viewModel)
    }
}

import BrimCore
import Cocoa

/// Builds the Settings window, its actions going to the tracking and the predicate's editor. It's presented as it's
/// shown and after each change.
@MainActor
enum SettingsComposer {
    static func window(tracking: Tracking, dependencies: AppDependencies, locale: Locale = .current) -> SettingsWindowController {
        let window = SettingsWindowController()
        let adapter = SettingsPresentationAdapter(
            tracking: tracking, check: dependencies.checkPredicate,
            presenter: SettingsPresenter(view: WeakSettingsView(window), storeDirectory: dependencies.storeDirectory, home: .homeDirectory, locale: locale))

        window.onWillShow = { adapter.present() }
        window.budget.onWarningChange = { percent in adapter.update { $0.setWarning(percent) } }
        window.budget.onCriticalChange = { percent in adapter.update { $0.setCritical(percent) } }
        window.budget.onRestoreDefaults = { adapter.update { $0.restoreDefaultThresholds() } }
        window.sources.onLogSourceEnabled = { enabled in adapter.update { $0.setLogSourceEnabled(enabled) } }
        window.sources.onApplyPredicate = { text in Task { await adapter.editor.apply(text) } }
        window.sources.onUseDefault = { adapter.editor.useDefault() }
        window.data.onRetentionDays = { days in adapter.update { $0.setRetentionDays(days) } }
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
    private let check: @MainActor (String) async throws(CancellationError) -> LogPredicateChecker.Outcome
    private let presenter: SettingsPresenter

    init(
        tracking: Tracking, check: @escaping @MainActor (String) async throws(CancellationError) -> LogPredicateChecker.Outcome,
        presenter: SettingsPresenter
    ) {
        self.tracking = tracking
        self.check = check
        self.presenter = presenter
    }

    func update(_ change: (inout Settings) -> Void) {
        tracking?.updateSettings(change)
        present()
    }

    func deleteAllData() {
        tracking?.deleteAllData()
        present()
    }

    func present() {
        guard let tracking else { return }
        presenter.present(settings: tracking.settings, notificationAuthorization: nil, isChecking: editor.isChecking, predicateProblem: editor.problem, restored: tracking.restored)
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

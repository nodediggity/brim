import Foundation

/// Words the settings for the Settings window, displaying them only when they change.
@MainActor
public final class SettingsPresenter {
    private let view: any SettingsView
    private let storeDirectory: URL
    private let home: URL
    private let locale: Locale
    private var shown: SettingsViewModel?

    public init(view: any SettingsView, storeDirectory: URL, home: URL, locale: Locale = .current) {
        self.view = view
        self.storeDirectory = storeDirectory
        self.home = home
        self.locale = locale
    }

    /// `notificationAuthorization` is `nil` until it's been read.
    public func present(
        settings: Settings, notificationAuthorization: NotificationAuthorization?, isChecking: Bool, predicateProblem: LogPredicateEditor.Problem?,
        restored: (events: Int, unreadable: Int)
    ) {
        let viewModel = Self.map(
            settings: settings, notificationAuthorization: notificationAuthorization, isChecking: isChecking, predicateProblem: predicateProblem,
            restored: restored, storeDirectory: storeDirectory,
            home: home, locale: locale)
        guard viewModel != shown else { return }
        shown = viewModel
        view.display(viewModel)
    }

    public nonisolated static func map(
        settings: Settings, notificationAuthorization: NotificationAuthorization?, isChecking: Bool, predicateProblem: LogPredicateEditor.Problem?,
        restored: (events: Int, unreadable: Int),
        storeDirectory: URL, home: URL, locale: Locale
    ) -> SettingsViewModel {
        SettingsViewModel(
            tabTitles: [
                settingsLocalized("Context budget", locale: locale), settingsLocalized("Sources", locale: locale),
                settingsLocalized("Privacy & data", locale: locale),
            ],
            budget: budget(settings, notificationAuthorization: notificationAuthorization, locale: locale),
            sources: sources(settings, isChecking: isChecking, problem: predicateProblem, locale: locale),
            data: data(settings, restored: restored, storeDirectory: storeDirectory, home: home, locale: locale))
    }

    private nonisolated static func budget(
        _ settings: Settings, notificationAuthorization: NotificationAuthorization?, locale: Locale
    ) -> SettingsViewModel.Budget {
        let defaults = Settings()
        return SettingsViewModel.Budget(
            warning: .init(
                title: settingsLocalized("Warning (amber) from", locale: locale), percent: settings.warningPercent, range: Settings.warningRange,
                value: percent(settings.warningPercent, locale: locale)),
            critical: .init(
                title: settingsLocalized("Critical (red) from", locale: locale), percent: settings.criticalPercent, range: Settings.criticalRange,
                value: percent(settings.criticalPercent, locale: locale)),
            restoreDefaultsTitle: settingsLocalized(
                "Restore defaults (\(percent(defaults.warningPercent, locale: locale)) / \(percent(defaults.criticalPercent, locale: locale)))",
                locale: locale),
            footer: settingsLocalized("The menu bar shows “Full” once a session has run out of context, whatever the thresholds.", locale: locale),
            notifications: .init(
                title: settingsLocalized("Notifications", locale: locale),
                switchTitle: settingsLocalized("Notify when a session reaches critical or runs out of context", locale: locale),
                description: settingsLocalized("At most one notification per session for each. Click one to open the session.", locale: locale),
                enabled: settings.notificationsEnabled,
                deniedCaption: settings.notificationsEnabled && notificationAuthorization == .denied
                    ? settingsLocalized("Notifications are turned off for Brim in System Settings → Notifications.", locale: locale) : nil))
    }

    private nonisolated static func sources(
        _ settings: Settings, isChecking: Bool, problem: LogPredicateEditor.Problem?, locale: Locale
    ) -> SettingsViewModel.Sources {
        SettingsViewModel.Sources(
            title: settingsLocalized("Sources", locale: locale),
            logTitle: settingsLocalized("Unified log (tier A)", locale: locale),
            logDescription: settingsLocalized("Streams each booted simulator's log. Exact token counts on iOS 27+.", locale: locale),
            logEnabled: settings.logSourceEnabled,
            probeTitle: settingsLocalized("Probe (tier C)", locale: locale),
            probeDescription: settingsLocalized("Listens for apps launched with the probe.", locale: locale),
            probeEnabled: settings.probeSourceEnabled,
            predicate: SettingsViewModel.Predicate(
                title: settingsLocalized("Log predicate (advanced)", locale: locale),
                inUse: LogStreamCommand.predicate(override: settings.predicateOverride),
                builtIn: LogStreamCommand.defaultPredicate,
                useDefaultTitle: settingsLocalized("Use default", locale: locale),
                applyTitle: settingsLocalized("Apply", locale: locale),
                isChecking: isChecking,
                problem: problem.map { wording(of: $0, locale: locale) },
                footer: settingsLocalized(
                    "Checked with log show on a booted simulator before use. Applying restarts the log streams.", locale: locale)))
    }

    private nonisolated static func wording(of problem: LogPredicateEditor.Problem, locale: Locale) -> String {
        switch problem {
        case .rejected(let reason) where reason.isEmpty: settingsLocalized("The log tool rejected this predicate.", locale: locale)
        case .rejected(let reason): settingsLocalized("The log tool rejected this predicate: \(reason)", locale: locale)
        case .noSimulatorBooted: settingsLocalized("Boot a simulator to check the predicate.", locale: locale)
        case .notChecked(let reason): settingsLocalized("Couldn't check the predicate: \(reason)", locale: locale)
        }
    }

    private nonisolated static func data(
        _ settings: Settings, restored: (events: Int, unreadable: Int), storeDirectory: URL, home: URL, locale: Locale
    ) -> SettingsViewModel.Data {
        SettingsViewModel.Data(
            privacyTitle: settingsLocalized("Privacy", locale: locale),
            captureTitle: settingsLocalized("Capture prompt and response text", locale: locale),
            captureDescription: settingsLocalized(
                "Off by default. Apps relaunched with the probe from now on send each request's prompt and response; Brim shows and stores them. Turning this off removes captured text, including stored history.",
                locale: locale),
            captureEnabled: settings.captureText,
            title: settingsLocalized("Data", locale: locale),
            retention: .init(
                title: settingsLocalized("Keep history for", locale: locale), days: settings.retentionDays, range: Settings.retentionRange,
                value: settingsLocalized("\(settings.retentionDays) days", locale: locale)),
            storedAtTitle: settingsLocalized("Stored at", locale: locale),
            storedAt: HomePathWording.path(storeDirectory.path, home: home),
            storedAtHelp: settingsLocalized("Show in Finder", locale: locale),
            restored: restoredRow(restored, locale: locale),
            deleteTitle: settingsLocalized("Delete all data…", locale: locale),
            confirmation: .init(
                title: settingsLocalized("Delete all stored events?", locale: locale),
                message: settingsLocalized("Removes every stored event and the sessions shown from them. This can't be undone.", locale: locale),
                deleteTitle: settingsLocalized("Delete all data", locale: locale),
                cancelTitle: settingsLocalized("Cancel", locale: locale)),
            footer: settingsLocalized("Brim makes no network connections. Everything stays on this Mac.", locale: locale))
    }

    private nonisolated static func restoredRow(_ restored: (events: Int, unreadable: Int), locale: Locale) -> SettingsViewModel.Row? {
        guard restored.events > 0 || restored.unreadable > 0 else { return nil }
        let events = settingsLocalized("\(restored.events) events", locale: locale)
        let value =
            restored.unreadable > 0
            ? settingsLocalized("\(events), \(restored.unreadable) unreadable lines", locale: locale)
            : events
        return SettingsViewModel.Row(title: settingsLocalized("Restored at launch", locale: locale), value: value)
    }

    private nonisolated static func percent(_ percent: Int, locale: Locale) -> String {
        TokenWording.percent(Double(percent) / 100, locale: locale)
    }
}

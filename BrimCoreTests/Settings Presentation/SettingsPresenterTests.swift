import BrimCore
import Foundation
import XCTest

@MainActor
final class SettingsPresenterTests: XCTestCase {
    func test_map_namesTheThreeTabs() {
        XCTAssertEqual(map().tabTitles, ["Context budget", "Sources", "Privacy & data"])
    }

    func test_map_wordsTheThresholdsAsPercentagesForTheLocale() {
        let budget = map(Settings(warningPercent: 55, criticalPercent: 90)).budget

        XCTAssertEqual(budget.warning, .init(title: "Warning (amber) from", percent: 55, range: 30...95, value: "55%"))
        XCTAssertEqual(budget.critical, .init(title: "Critical (red) from", percent: 90, range: 35...100, value: "90%"))
        XCTAssertEqual(budget.restoreDefaultsTitle, "Restore defaults (60% / 85%)")
        XCTAssertEqual(budget.footer, "The menu bar shows “Full” once a session has run out of context, whatever the thresholds.")

        XCTAssertEqual(map(locale: Locale(identifier: "fr_FR")).budget.warning.value, "60\u{00A0}%", "French puts a no-break space before the sign")
    }

    func test_map_wordsTheNotificationsSwitch() {
        let notifications = map(Settings(notificationsEnabled: false)).budget.notifications

        XCTAssertEqual(notifications.title, "Notifications")
        XCTAssertEqual(notifications.switchTitle, "Notify when a session reaches critical or runs out of context")
        XCTAssertEqual(notifications.description, "At most one notification per session for each. Click one to open the session.")
        XCTAssertFalse(notifications.enabled)
        XCTAssertTrue(map().budget.notifications.enabled)
    }

    func test_map_saysNotificationsAreOffInSystemSettingsOnlyWhileTheSwitchIsOnAndTheyAreDenied() {
        let caption = "Notifications are turned off for Brim in System Settings → Notifications."

        XCTAssertEqual(map(notificationAuthorization: .denied).budget.notifications.deniedCaption, caption)
        XCTAssertNil(map(Settings(notificationsEnabled: false), notificationAuthorization: .denied).budget.notifications.deniedCaption)
        for authorization in [nil, NotificationAuthorization.undecided, .authorized, .provisional] {
            XCTAssertNil(map(notificationAuthorization: authorization).budget.notifications.deniedCaption, "\(String(describing: authorization))")
        }
    }

    func test_map_wordsTheProbeSource() {
        XCTAssertTrue(map().sources.probeEnabled)

        let sources = map(Settings(probeSourceEnabled: false)).sources

        XCTAssertEqual(sources.probeTitle, "Probe (tier C)")
        XCTAssertEqual(sources.probeDescription, "Listens for apps launched with the probe.")
        XCTAssertFalse(sources.probeEnabled)
        XCTAssertTrue(sources.logEnabled)
    }

    func test_map_wordsTheLogSourceAndThePredicateInUse() {
        let sources = map(Settings(logSourceEnabled: false, predicateOverride: "subsystem == \"x\"")).sources

        XCTAssertEqual(sources.title, "Sources")
        XCTAssertEqual(sources.logTitle, "Unified log (tier A)")
        XCTAssertEqual(sources.logDescription, "Streams each booted simulator's log. Exact token counts on iOS 27+.")
        XCTAssertFalse(sources.logEnabled)
        XCTAssertEqual(sources.predicate.title, "Log predicate (advanced)")
        XCTAssertEqual(sources.predicate.inUse, "subsystem == \"x\"")
        XCTAssertEqual(sources.predicate.builtIn, LogStreamCommand.defaultPredicate)
        XCTAssertEqual(sources.predicate.useDefaultTitle, "Use default")
        XCTAssertEqual(sources.predicate.applyTitle, "Apply")
        XCTAssertFalse(sources.predicate.isChecking)
        XCTAssertNil(sources.predicate.problem)
        XCTAssertEqual(sources.predicate.footer, "Checked with log show on a booted simulator before use. Applying restarts the log streams.")
    }

    func test_map_showsTheBuiltInPredicateWhenThereIsNoOverride() {
        XCTAssertEqual(map().sources.predicate.inUse, LogStreamCommand.defaultPredicate)
    }

    func test_map_wordsWhatStoppedAPredicate() {
        let problems: [(LogPredicateEditor.Problem, String)] = [
            (.rejected(reason: "Bad predicate"), "The log tool rejected this predicate: Bad predicate"),
            (.rejected(reason: ""), "The log tool rejected this predicate."),
            (.noSimulatorBooted, "Boot a simulator to check the predicate."),
            (.notChecked(reason: "Timed out"), "Couldn't check the predicate: Timed out"),
        ]

        for (problem, text) in problems {
            XCTAssertEqual(map(predicateProblem: problem).sources.predicate.problem, text, "\(problem)")
        }
    }

    func test_canApply_onlyAChangedPredicateAndNotWhileChecking() {
        let predicate = map(Settings(predicateOverride: "a")).sources.predicate

        XCTAssertTrue(predicate.canApply("b"))
        XCTAssertFalse(predicate.canApply("a"))
        XCTAssertFalse(map(Settings(predicateOverride: "a"), isChecking: true).sources.predicate.canApply("b"))
    }

    func test_map_wordsTheDataTab() {
        let data = map(
            Settings(retentionDays: 1),
            storeDirectory: URL(fileURLWithPath: "/Users/me/Library/Containers/sh.brim.BrimApp/Data/Library/Application Support/Brim/events"),
            home: URL(fileURLWithPath: "/Users/me")
        ).data

        XCTAssertEqual(data.title, "Data")
        XCTAssertEqual(data.retention, .init(title: "Keep history for", days: 1, range: 1...90, value: "1 day"))
        XCTAssertEqual(map(Settings(retentionDays: 30)).data.retention.value, "30 days")
        XCTAssertEqual(data.storedAtTitle, "Stored at")
        XCTAssertEqual(data.storedAt, "~/Library/Containers/sh.brim.BrimApp/Data/Library/Application Support/Brim/events")
        XCTAssertEqual(data.storedAtHelp, "Show in Finder")
        XCTAssertEqual(data.deleteTitle, "Delete all data…")
        XCTAssertEqual(
            data.confirmation,
            .init(
                title: "Delete all stored events?", message: "Removes every stored event and the sessions shown from them. This can't be undone.",
                deleteTitle: "Delete all data", cancelTitle: "Cancel"))
        XCTAssertEqual(data.footer, "Brim makes no network connections. Everything stays on this Mac.")
    }

    func test_map_wordsTheCaptureSwitch() {
        let data = map().data

        XCTAssertEqual(data.privacyTitle, "Privacy")
        XCTAssertEqual(data.captureTitle, "Capture prompt and response text")
        XCTAssertEqual(
            data.captureDescription,
            "Off by default. Apps relaunched with the probe from now on send each request's prompt and response; Brim shows and stores them. Turning this off removes captured text, including stored history."
        )
        XCTAssertFalse(data.captureEnabled)
        XCTAssertTrue(map(Settings(captureText: true)).data.captureEnabled)
    }

    func test_map_keepsAStoreOutsideTheHomeFolderAsItIs() {
        XCTAssertEqual(map(storeDirectory: URL(fileURLWithPath: "/tmp/events"), home: URL(fileURLWithPath: "/Users/me")).data.storedAt, "/tmp/events")
    }

    func test_map_wordsWhatWasRestoredOnlyWhenThereWasAny() {
        XCTAssertNil(map(restored: (0, 0)).data.restored)
        XCTAssertEqual(map(restored: (1, 0)).data.restored, .init(title: "Restored at launch", value: "1 event"))
        XCTAssertEqual(map(restored: (1_200, 0)).data.restored?.value, "1,200 events")
        XCTAssertEqual(map(restored: (0, 1)).data.restored?.value, "0 events, 1 unreadable line")
        XCTAssertEqual(map(restored: (5, 3)).data.restored?.value, "5 events, 3 unreadable lines")
    }

    func test_present_displaysOnlyWhenTheViewModelChanges() {
        let view = SettingsViewSpy()
        let sut = SettingsPresenter(
            view: view, storeDirectory: URL(fileURLWithPath: "/tmp/events"), home: URL(fileURLWithPath: "/Users/me"),
            locale: Locale(identifier: "en_US"))

        sut.present(settings: Settings(), notificationAuthorization: nil, isChecking: false, predicateProblem: nil, restored: (0, 0))
        sut.present(settings: Settings(), notificationAuthorization: nil, isChecking: false, predicateProblem: nil, restored: (0, 0))
        sut.present(settings: Settings(retentionDays: 3), notificationAuthorization: nil, isChecking: false, predicateProblem: nil, restored: (0, 0))

        XCTAssertEqual(view.viewModels.map(\.data.retention.days), [7, 3])
    }

    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "Settings")
    }

    func test_predicateAnnouncements_tellOfAProblemWhenItAppearsOrChanges() {
        let rejected = map(predicateProblem: .rejected(reason: "bad")).sources.predicate
        let unchecked = map(predicateProblem: .noSimulatorBooted).sources.predicate
        let none = map().sources.predicate

        XCTAssertEqual(rejected.announcements(since: none), ["The log tool rejected this predicate: bad"])
        XCTAssertEqual(unchecked.announcements(since: rejected), ["Boot a simulator to check the predicate."])
        XCTAssertEqual(rejected.announcements(since: rejected), [])
        XCTAssertEqual(none.announcements(since: rejected), [])
        XCTAssertEqual(rejected.announcements(since: nil), [])
    }

    func test_predicateAnnouncements_tellOfAProblemAgainWhenACheckEndsWithIt() {
        let unchecked = map(predicateProblem: .noSimulatorBooted).sources.predicate
        let checkingAgain = map(isChecking: true, predicateProblem: .noSimulatorBooted).sources.predicate

        XCTAssertEqual(unchecked.announcements(since: checkingAgain), ["Boot a simulator to check the predicate."])
        XCTAssertEqual(checkingAgain.announcements(since: unchecked), [])
        XCTAssertEqual(checkingAgain.announcements(since: checkingAgain), [])
    }

    // MARK: - Helpers

    @MainActor
    private final class SettingsViewSpy: SettingsView {
        private(set) var viewModels: [SettingsViewModel] = []

        func display(_ viewModel: SettingsViewModel) { viewModels.append(viewModel) }
    }

    private func map(
        _ settings: Settings = Settings(), notificationAuthorization: NotificationAuthorization? = nil, isChecking: Bool = false,
        predicateProblem: LogPredicateEditor.Problem? = nil, restored: (events: Int, unreadable: Int) = (0, 0),
        storeDirectory: URL = URL(fileURLWithPath: "/tmp/events"),
        home: URL = URL(fileURLWithPath: "/Users/me"), locale: Locale = Locale(identifier: "en_US")
    ) -> SettingsViewModel {
        SettingsPresenter.map(
            settings: settings, notificationAuthorization: notificationAuthorization, isChecking: isChecking, predicateProblem: predicateProblem,
            restored: restored, storeDirectory: storeDirectory, home: home, locale: locale)
    }
}

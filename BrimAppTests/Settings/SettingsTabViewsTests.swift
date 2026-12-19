import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class BudgetSettingsViewTests: XCTestCase {
    func test_display_showsEachThresholdOnItsSliderWithItsPercentage() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel(Settings(warningPercent: 55, criticalPercent: 90)).budget)

        XCTAssertEqual(sut.warning.slider.integerValue, 55)
        XCTAssertEqual(sut.warning.slider.minValue, 30)
        XCTAssertEqual(sut.warning.slider.maxValue, 95)
        XCTAssertEqual(sut.warning.slider.numberOfTickMarks, 14)
        XCTAssertEqual(sut.warning.value.stringValue, "55%")
        XCTAssertEqual(sut.critical.slider.integerValue, 90)
        XCTAssertEqual(sut.critical.value.stringValue, "90%")
        XCTAssertEqual(sut.restoreDefaults.title, "Restore defaults (60% / 85%)")
    }

    func test_sliders_areNamedByTheirThresholdsTitleForVoiceOver() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel().budget)

        XCTAssertEqual(accessibilityName(of: sut.warning.slider), "Warning (amber) from")
        XCTAssertEqual(accessibilityName(of: sut.critical.slider), "Critical (red) from")
    }

    func test_movingASliderAndRestoringTheDefaults_askForTheChange() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().budget)
        var asked: [String] = []
        sut.onWarningChange = { asked.append("warning \($0)") }
        sut.onCriticalChange = { asked.append("critical \($0)") }
        sut.onRestoreDefaults = { asked.append("defaults") }

        sut.warning.slider.integerValue = 70
        sut.warning.slider.sendAction(sut.warning.slider.action, to: sut.warning.slider.target)
        sut.critical.slider.integerValue = 95
        sut.critical.slider.sendAction(sut.critical.slider.action, to: sut.critical.slider.target)
        sut.restoreDefaults.performClick(nil)

        XCTAssertEqual(asked, ["warning 70", "critical 95", "defaults"])
    }

    func test_display_showsTheNotificationsSwitchAndTheCaptionOnlyWhileNotificationsAreOffInSystemSettings() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel(Settings(notificationsEnabled: false)).budget)

        XCTAssertEqual(sut.notificationsHeader.stringValue, "Notifications")
        XCTAssertEqual(sut.notificationsTitle.stringValue, "Notify when a session reaches critical or runs out of context")
        XCTAssertEqual(sut.notificationsDescription.stringValue, "At most one notification per session for each. Click one to open the session.")
        XCTAssertEqual(sut.notificationsSwitch.state, .off)
        XCTAssertTrue(sut.deniedCaption.isHidden)

        sut.display(makeSettingsViewModel(notificationAuthorization: .denied).budget)

        XCTAssertEqual(sut.notificationsSwitch.state, .on)
        XCTAssertFalse(sut.deniedCaption.isHidden)
        XCTAssertEqual(sut.deniedText.stringValue, "Notifications are turned off for Brim in System Settings → Notifications.")
    }

    func test_notificationsSwitch_isNamedByItsRowsTitleForVoiceOver() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel().budget)

        XCTAssertEqual(accessibilityName(of: sut.notificationsSwitch), "Notify when a session reaches critical or runs out of context")
    }

    func test_notificationsSwitch_flippedAsksForTheChange() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().budget)
        var asked: [Bool] = []
        sut.onNotificationsEnabled = { asked.append($0) }

        sut.notificationsSwitch.state = .off
        sut.notificationsSwitch.sendAction(sut.notificationsSwitch.action, to: sut.notificationsSwitch.target)

        XCTAssertEqual(asked, [false])
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> BudgetSettingsView {
        let sut = BudgetSettingsView()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}

@MainActor
final class SourcesSettingsViewTests: XCTestCase {
    func test_display_showsTheLogsAndTheProbesSwitchesAndFillsTheEditorWithThePredicateInUse() {
        let sut = makeSUT()

        sut.display(
            makeSettingsViewModel(Settings(logSourceEnabled: false, probeSourceEnabled: false, predicateOverride: "subsystem == \"x\"")).sources)

        XCTAssertEqual(sut.logSwitch.state, .off)
        XCTAssertEqual(sut.probeSwitch.state, .off)
        XCTAssertEqual(sut.probeTitle.stringValue, "Probe (tier C)")
        XCTAssertEqual(sut.probeDescription.stringValue, "Listens for apps launched with the probe.")
        XCTAssertEqual(sut.editor.string, "subsystem == \"x\"")
        XCTAssertFalse(sut.apply.isEnabled)
        XCTAssertTrue(sut.problem.isHidden)
        XCTAssertTrue(sut.spinner.isHidden)
    }

    func test_logAndProbeSwitches_areNamedByTheirRowsTitlesForVoiceOver() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel().sources)

        XCTAssertEqual(accessibilityName(of: sut.logSwitch), "Unified log (tier A)")
        XCTAssertEqual(accessibilityName(of: sut.probeSwitch), "Probe (tier C)")
    }

    func test_apply_isEnabledOnceTheDraftDiffersAndAsksToApplyIt() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().sources)
        var applied: [String] = []
        sut.onApplyPredicate = { applied.append($0) }

        sut.editor.string = "subsystem == \"x\""
        sut.textDidChange(Notification(name: NSText.didChangeNotification, object: sut.editor))
        XCTAssertTrue(sut.apply.isEnabled)
        sut.apply.performClick(nil)

        XCTAssertEqual(applied, ["subsystem == \"x\""])
    }

    func test_display_keepsADraftWhileThePredicateInUseStaysTheSame() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().sources)

        sut.editor.string = "draft"
        sut.display(makeSettingsViewModel(isChecking: true).sources)

        XCTAssertEqual(sut.editor.string, "draft")
        XCTAssertFalse(sut.apply.isEnabled)
        XCTAssertFalse(sut.spinner.isHidden)
    }

    func test_useDefault_putsTheBuiltInPredicateInTheEditorAndAsksForIt() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().sources)
        var asked = 0
        sut.onUseDefault = { asked += 1 }

        sut.editor.string = "draft"
        sut.useDefault.performClick(nil)

        XCTAssertEqual(sut.editor.string, LogStreamCommand.defaultPredicate)
        XCTAssertEqual(asked, 1)
    }

    func test_predicateEditor_isNamedByItsSectionsTitleForVoiceOver() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel().sources)

        XCTAssertEqual(sut.editor.accessibilityLabel(), "Log predicate (advanced)")
    }

    func test_display_showsWhatStoppedAPredicate() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel(predicateProblem: .noSimulatorBooted).sources)

        XCTAssertFalse(sut.problem.isHidden)
        XCTAssertEqual(sut.problemText.stringValue, "Boot a simulator to check the predicate.")
    }

    func test_display_announcesWhatStoppedAPredicateAsItAppears() {
        let sut = makeSUT()
        var announced: [String] = []
        sut.postAccessibility = { _, notification, info in
            if notification == .announcementRequested, let text = info?[.announcement] as? String { announced.append(text) }
        }

        sut.display(makeSettingsViewModel().sources)
        sut.display(makeSettingsViewModel(predicateProblem: .noSimulatorBooted).sources)
        sut.display(makeSettingsViewModel(predicateProblem: .noSimulatorBooted).sources)

        XCTAssertEqual(announced, ["Boot a simulator to check the predicate."])
    }

    func test_logSwitch_asksToTurnTheLogOffAndOn() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().sources)
        var asked: [Bool] = []
        sut.onLogSourceEnabled = { asked.append($0) }

        sut.logSwitch.performClick(nil)
        sut.logSwitch.performClick(nil)

        XCTAssertEqual(asked, [false, true])
    }

    func test_probeSwitch_asksToTurnTheProbeOffAndOn() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().sources)
        var asked: [Bool] = []
        sut.onProbeSourceEnabled = { asked.append($0) }

        sut.probeSwitch.performClick(nil)
        sut.probeSwitch.performClick(nil)

        XCTAssertEqual(asked, [false, true])
        XCTAssertEqual(sut.probeSwitch.state, .on)
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> SourcesSettingsView {
        let sut = SourcesSettingsView()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}

@MainActor
final class DataSettingsViewTests: XCTestCase {
    func test_display_showsTheRetentionWhereTheHistoryIsAndWhatWasRestored() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel(Settings(retentionDays: 30)).data)

        XCTAssertEqual(sut.retentionValue.stringValue, "30 days")
        XCTAssertEqual(sut.stepper.integerValue, 30)
        XCTAssertEqual(sut.storedAt.stringValue, "~/Library/Containers/bar.brim.BrimApp/Data/Library/Application Support/Brim/events")
        XCTAssertEqual(sut.storedAt.toolTip, "Show in Finder")
        XCTAssertEqual(sut.restoredValue.stringValue, "1,204 events")
        XCTAssertFalse(sut.restoredRow.isHidden)

        sut.display(makeSettingsViewModel(restored: (0, 0)).data)
        XCTAssertTrue(sut.restoredRow.isHidden)
    }

    func test_stepper_isNamedByTheRetentionsTitleForVoiceOver() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel().data)

        XCTAssertFalse(sut.retentionTitle.stringValue.isEmpty)
        XCTAssertEqual(accessibilityName(of: sut.stepper), sut.retentionTitle.stringValue)
    }

    func test_captureSwitch_showsItsTitlesAndTheSettingInAPrivacySectionTheFooterCloses() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel(Settings(captureText: true)).data)

        XCTAssertEqual(sut.privacyHeader.stringValue, "Privacy")
        XCTAssertEqual(sut.privacyFooter.stringValue, "Brim makes no network connections. Everything stays on this Mac.")
        XCTAssertEqual(sut.dataHeader.stringValue, "Data")
        XCTAssertEqual(sut.captureTitle.stringValue, "Capture prompt and response text")
        XCTAssertTrue(sut.captureDescription.stringValue.hasPrefix("Off by default."))
        XCTAssertEqual(sut.captureSwitch.state, .on)
        XCTAssertEqual(accessibilityName(of: sut.captureSwitch), "Capture prompt and response text")

        sut.display(makeSettingsViewModel().data)
        XCTAssertEqual(sut.captureSwitch.state, .off)
    }

    func test_stepperCaptureSwitchAndFolder_askForTheirActions() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().data)
        var asked: [String] = []
        sut.onRetentionDays = { asked.append("days \($0)") }
        sut.onShowStore = { asked.append("show") }
        sut.onCaptureText = { asked.append("capture \($0)") }

        sut.stepper.integerValue = 8
        sut.stepper.sendAction(sut.stepper.action, to: sut.stepper.target)
        sut.captureSwitch.state = .on
        sut.captureSwitch.sendAction(sut.captureSwitch.action, to: sut.captureSwitch.target)
        sut.captureSwitch.state = .off
        sut.captureSwitch.sendAction(sut.captureSwitch.action, to: sut.captureSwitch.target)
        sut.storedAt.onPress()

        XCTAssertEqual(asked, ["days 8", "capture true", "capture false", "show"])
    }

    func test_deleteAllData_asksToConfirmAndDeletesOnlyOnceConfirmed() {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel().data)
        var confirmations: [(SettingsViewModel.Confirmation, () -> Void)] = []
        var deletes = 0
        sut.confirm = { confirmations.append(($0, $1)) }
        sut.onDeleteAll = { deletes += 1 }

        sut.deleteAll.performClick(nil)
        XCTAssertEqual(confirmations.map(\.0.title), ["Delete all stored events?"])
        XCTAssertEqual(deletes, 0)

        confirmations.first?.1()
        XCTAssertEqual(deletes, 1)
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> DataSettingsView {
        let sut = DataSettingsView()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}

/// What VoiceOver reads as the control's name.
@MainActor
private func accessibilityName(of control: NSControl) -> String? {
    control.accessibilityLabel()
}

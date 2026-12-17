import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct BudgetSettingsViewTests {
    @Test("Shows each threshold on its slider with its percentage") func thresholds() {
        let sut = BudgetSettingsView()

        sut.display(makeSettingsViewModel(Settings(warningPercent: 55, criticalPercent: 90)).budget)

        #expect(sut.warning.slider.integerValue == 55)
        #expect(sut.warning.slider.minValue == 30)
        #expect(sut.warning.slider.maxValue == 95)
        #expect(sut.warning.slider.numberOfTickMarks == 14)
        #expect(sut.warning.value.stringValue == "55%")
        #expect(sut.critical.slider.integerValue == 90)
        #expect(sut.critical.value.stringValue == "90%")
        #expect(sut.restoreDefaults.title == "Restore defaults (60% / 85%)")
    }

    @Test("Each slider is named by its threshold's title for VoiceOver") func sliderNames() {
        let sut = BudgetSettingsView()

        sut.display(makeSettingsViewModel().budget)

        #expect(accessibilityName(of: sut.warning.slider) == "Warning (amber) from")
        #expect(accessibilityName(of: sut.critical.slider) == "Critical (red) from")
    }

    @Test("Moving a slider and restoring the defaults ask for the change") func actions() {
        let sut = BudgetSettingsView()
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

        #expect(asked == ["warning 70", "critical 95", "defaults"])
    }

    @Test("Shows the notifications switch, and the caption only while notifications are off in System Settings") func notifications() {
        let sut = BudgetSettingsView()

        sut.display(makeSettingsViewModel(Settings(notificationsEnabled: false)).budget)

        #expect(sut.notificationsHeader.stringValue == "Notifications")
        #expect(sut.notificationsTitle.stringValue == "Notify when a session reaches critical or runs out of context")
        #expect(sut.notificationsDescription.stringValue == "At most one notification per session for each. Click one to open the session.")
        #expect(sut.notificationsSwitch.state == .off)
        #expect(sut.deniedCaption.isHidden)

        sut.display(makeSettingsViewModel(notificationAuthorization: .denied).budget)

        #expect(sut.notificationsSwitch.state == .on)
        #expect(!sut.deniedCaption.isHidden)
        #expect(sut.deniedText.stringValue == "Notifications are turned off for Brim in System Settings → Notifications.")
    }

    @Test("The notifications switch is named by its row's title for VoiceOver") func notificationsSwitchName() {
        let sut = BudgetSettingsView()

        sut.display(makeSettingsViewModel().budget)

        #expect(accessibilityName(of: sut.notificationsSwitch) == "Notify when a session reaches critical or runs out of context")
    }

    @Test("Flipping the notifications switch asks for the change") func notificationsSwitch() {
        let sut = BudgetSettingsView()
        sut.display(makeSettingsViewModel().budget)
        var asked: [Bool] = []
        sut.onNotificationsEnabled = { asked.append($0) }

        sut.notificationsSwitch.state = .off
        sut.notificationsSwitch.sendAction(sut.notificationsSwitch.action, to: sut.notificationsSwitch.target)

        #expect(asked == [false])
    }
}

@MainActor
struct SourcesSettingsViewTests {
    @Test("Shows the log's and the probe's switches and fills the editor with the predicate in use") func display() {
        let sut = SourcesSettingsView()

        sut.display(
            makeSettingsViewModel(Settings(logSourceEnabled: false, probeSourceEnabled: false, predicateOverride: "subsystem == \"x\"")).sources)

        #expect(sut.logSwitch.state == .off)
        #expect(sut.probeSwitch.state == .off)
        #expect(sut.probeTitle.stringValue == "Probe (tier C)")
        #expect(sut.probeDescription.stringValue == "Listens for apps launched with the probe.")
        #expect(sut.editor.string == "subsystem == \"x\"")
        #expect(!sut.apply.isEnabled)
        #expect(sut.problem.isHidden)
        #expect(sut.spinner.isHidden)
    }

    @Test("The log's and the probe's switches are named by their rows' titles for VoiceOver") func switchNames() {
        let sut = SourcesSettingsView()

        sut.display(makeSettingsViewModel().sources)

        #expect(accessibilityName(of: sut.logSwitch) == "Unified log (tier A)")
        #expect(accessibilityName(of: sut.probeSwitch) == "Probe (tier C)")
    }

    @Test("Apply is enabled once the draft differs, and asks to apply it") func apply() {
        let sut = SourcesSettingsView()
        sut.display(makeSettingsViewModel().sources)
        var applied: [String] = []
        sut.onApplyPredicate = { applied.append($0) }

        sut.editor.string = "subsystem == \"x\""
        sut.textDidChange(Notification(name: NSText.didChangeNotification, object: sut.editor))
        #expect(sut.apply.isEnabled)
        sut.apply.performClick(nil)

        #expect(applied == ["subsystem == \"x\""])
    }

    @Test("A draft is kept while the predicate in use stays the same") func draftKept() {
        let sut = SourcesSettingsView()
        sut.display(makeSettingsViewModel().sources)

        sut.editor.string = "draft"
        sut.display(makeSettingsViewModel(isChecking: true).sources)

        #expect(sut.editor.string == "draft")
        #expect(!sut.apply.isEnabled)
        #expect(!sut.spinner.isHidden)
    }

    @Test("Use default puts the built-in predicate in the editor and asks for it") func useDefault() {
        let sut = SourcesSettingsView()
        sut.display(makeSettingsViewModel().sources)
        var asked = 0
        sut.onUseDefault = { asked += 1 }

        sut.editor.string = "draft"
        sut.useDefault.performClick(nil)

        #expect(sut.editor.string == LogStreamCommand.defaultPredicate)
        #expect(asked == 1)
    }

    @Test("The predicate's editor is named by its section's title for VoiceOver") func editorName() {
        let sut = SourcesSettingsView()

        sut.display(makeSettingsViewModel().sources)

        #expect(sut.editor.accessibilityLabel() == "Log predicate (advanced)")
    }

    @Test("Shows what stopped a predicate") func problem() {
        let sut = SourcesSettingsView()

        sut.display(makeSettingsViewModel(predicateProblem: .noSimulatorBooted).sources)

        #expect(!sut.problem.isHidden)
        #expect(sut.problemText.stringValue == "Boot a simulator to check the predicate.")
    }

    @Test("What stopped a predicate is announced as it appears") func announcesProblem() {
        let sut = SourcesSettingsView()
        var announced: [String] = []
        sut.postAccessibility = { _, notification, info in
            if notification == .announcementRequested, let text = info?[.announcement] as? String { announced.append(text) }
        }

        sut.display(makeSettingsViewModel().sources)
        sut.display(makeSettingsViewModel(predicateProblem: .noSimulatorBooted).sources)
        sut.display(makeSettingsViewModel(predicateProblem: .noSimulatorBooted).sources)

        #expect(announced == ["Boot a simulator to check the predicate."])
    }

    @Test("The switch asks to turn the log off and on") func logSwitch() {
        let sut = SourcesSettingsView()
        sut.display(makeSettingsViewModel().sources)
        var asked: [Bool] = []
        sut.onLogSourceEnabled = { asked.append($0) }

        sut.logSwitch.performClick(nil)
        sut.logSwitch.performClick(nil)

        #expect(asked == [false, true])
    }

    @Test("The probe's switch asks to turn the probe off and on") func probeSwitch() {
        let sut = SourcesSettingsView()
        sut.display(makeSettingsViewModel().sources)
        var asked: [Bool] = []
        sut.onProbeSourceEnabled = { asked.append($0) }

        sut.probeSwitch.performClick(nil)
        sut.probeSwitch.performClick(nil)

        #expect(asked == [false, true])
        #expect(sut.probeSwitch.state == .on)
    }
}

@MainActor
struct DataSettingsViewTests {
    @Test("Shows the retention, where the history is and what was restored") func display() {
        let sut = DataSettingsView()

        sut.display(makeSettingsViewModel(Settings(retentionDays: 30)).data)

        #expect(sut.retentionValue.stringValue == "30 days")
        #expect(sut.stepper.integerValue == 30)
        #expect(sut.storedAt.stringValue == "~/Library/Containers/sh.brim.BrimApp/Data/Library/Application Support/Brim/events")
        #expect(sut.storedAt.toolTip == "Show in Finder")
        #expect(sut.restoredValue.stringValue == "1,204 events")
        #expect(!sut.restoredRow.isHidden)

        sut.display(makeSettingsViewModel(restored: (0, 0)).data)
        #expect(sut.restoredRow.isHidden)
    }

    @Test("The stepper is named by the retention's title for VoiceOver") func stepperName() {
        let sut = DataSettingsView()

        sut.display(makeSettingsViewModel().data)

        #expect(!sut.retentionTitle.stringValue.isEmpty)
        #expect(accessibilityName(of: sut.stepper) == sut.retentionTitle.stringValue)
    }

    @Test("The capture switch shows its titles and the setting, in a Privacy section the footer closes") func capture() {
        let sut = DataSettingsView()

        sut.display(makeSettingsViewModel(Settings(captureText: true)).data)

        #expect(sut.privacyHeader.stringValue == "Privacy")
        #expect(sut.privacyFooter.stringValue == "Brim makes no network connections. Everything stays on this Mac.")
        #expect(sut.dataHeader.stringValue == "Data")
        #expect(sut.captureTitle.stringValue == "Capture prompt and response text")
        #expect(sut.captureDescription.stringValue.hasPrefix("Off by default."))
        #expect(sut.captureSwitch.state == .on)
        #expect(accessibilityName(of: sut.captureSwitch) == "Capture prompt and response text")

        sut.display(makeSettingsViewModel().data)
        #expect(sut.captureSwitch.state == .off)
    }

    @Test("The stepper, the capture switch and the folder ask for their actions") func actions() {
        let sut = DataSettingsView()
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

        #expect(asked == ["days 8", "capture true", "capture false", "show"])
    }

    @Test("Delete all data asks to confirm, and deletes only once confirmed") func delete() {
        let sut = DataSettingsView()
        sut.display(makeSettingsViewModel().data)
        var confirmations: [(SettingsViewModel.Confirmation, () -> Void)] = []
        var deletes = 0
        sut.confirm = { confirmations.append(($0, $1)) }
        sut.onDeleteAll = { deletes += 1 }

        sut.deleteAll.performClick(nil)
        #expect(confirmations.map(\.0.title) == ["Delete all stored events?"])
        #expect(deletes == 0)

        confirmations.first?.1()
        #expect(deletes == 1)
    }
}

/// What VoiceOver reads as the control's name.
@MainActor
private func accessibilityName(of control: NSControl) -> String? {
    control.accessibilityLabel()
}

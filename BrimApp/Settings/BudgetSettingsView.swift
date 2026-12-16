import BrimCore
import Cocoa

/// The Context budget tab.
final class BudgetSettingsView: NSView {
    var onWarningChange: (Int) -> Void {
        get { warning.onChange }
        set { warning.onChange = newValue }
    }
    var onCriticalChange: (Int) -> Void {
        get { critical.onChange }
        set { critical.onChange = newValue }
    }
    var onRestoreDefaults: () -> Void {
        get { restoreDefaults.onPress }
        set { restoreDefaults.onPress = newValue }
    }

    var onNotificationsEnabled: (Bool) -> Void = { _ in }

    let warning = ThresholdSlider()
    let critical = ThresholdSlider()
    let restoreDefaults = ActionButton(title: "")
    var notificationsHeader: NSTextField { notifications.header }
    let notificationsTitle = NSTextField.label("", .body)
    let notificationsDescription = NSTextField(wrappingLabelWithString: "")
    let notificationsSwitch = NSSwitch()
    /// The caption's row, hidden while there's nothing to say.
    var deniedCaption: NSView { notifications.row(for: deniedLine) }
    let deniedText = NSTextField(wrappingLabelWithString: "")
    private let deniedLine: NSStackView
    private let section: SettingsFormSection
    private let notifications: SettingsFormSection

    init() {
        deniedLine = .settingsCaption(deniedText, symbol: "exclamationmark.triangle", color: .brimAmber)
        section = SettingsFormSection(rows: [warning, critical, NSStackView.settingsRow([restoreDefaults])], footer: true)
        notifications = SettingsFormSection(
            rows: [NSStackView.settingsTitle(notificationsTitle, description: notificationsDescription, control: notificationsSwitch), deniedLine],
            header: true)
        super.init(frame: .zero)
        critical.title.widthAnchor.constraint(equalTo: warning.title.widthAnchor).isActive = true
        notificationsSwitch.controlSize = .mini
        notificationsSwitch.target = self
        notificationsSwitch.action = #selector(switched)
        deniedCaption.isHidden = true
        addPinned(SettingsFormPage(sections: [section, notifications]))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: SettingsViewModel.Budget) {
        warning.display(viewModel.warning)
        critical.display(viewModel.critical)
        restoreDefaults.title = viewModel.restoreDefaultsTitle
        section.footer.stringValue = viewModel.footer
        let notifications = viewModel.notifications
        self.notifications.header.stringValue = notifications.title
        notificationsTitle.stringValue = notifications.switchTitle
        notificationsDescription.stringValue = notifications.description
        notificationsSwitch.state = notifications.enabled ? .on : .off
        notificationsSwitch.setAccessibilityLabel(notifications.switchTitle)
        deniedCaption.isHidden = notifications.deniedCaption == nil
        deniedText.stringValue = notifications.deniedCaption ?? ""
    }

    @objc private func switched() {
        onNotificationsEnabled(notificationsSwitch.state == .on)
    }
}

/// A threshold's title, its slider in steps of 5 and its percentage.
final class ThresholdSlider: NSStackView {
    var onChange: (Int) -> Void = { _ in }

    let title = NSTextField.label("", .body)
    let slider = NSSlider()
    let value = NSTextField.label("", .body, color: .secondaryLabelColor)

    init() {
        super.init(frame: .zero)
        slider.allowsTickMarkValuesOnly = true
        slider.target = self
        slider.action = #selector(changed)
        slider.setContentHuggingPriority(.init(1), for: .horizontal)
        value.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        value.alignment = .right
        value.widthAnchor.constraint(equalToConstant: 44).isActive = true
        title.setContentCompressionResistancePriority(.required, for: .horizontal)
        [title, slider, value].forEach(addArrangedSubview)
        alignment = .centerY
        spacing = 8
        setCustomSpacing(16, after: title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ threshold: SettingsViewModel.Threshold) {
        title.stringValue = threshold.title
        slider.minValue = Double(threshold.range.lowerBound)
        slider.maxValue = Double(threshold.range.upperBound)
        slider.numberOfTickMarks = (threshold.range.upperBound - threshold.range.lowerBound) / 5 + 1
        slider.integerValue = threshold.percent
        slider.setAccessibilityLabel(threshold.title)
        value.stringValue = threshold.value
    }

    @objc private func changed() {
        onChange(slider.integerValue)
    }
}

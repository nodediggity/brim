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

    let warning = ThresholdSlider()
    let critical = ThresholdSlider()
    let restoreDefaults = ActionButton(title: "")
    private let section: SettingsFormSection

    init() {
        section = SettingsFormSection(rows: [warning, critical, NSStackView.settingsRow([restoreDefaults], leading: 1)], footer: true)
        super.init(frame: .zero)
        critical.title.widthAnchor.constraint(equalTo: warning.title.widthAnchor).isActive = true
        addPinned(SettingsFormPage(sections: [section]))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: SettingsViewModel.Budget) {
        warning.display(viewModel.warning)
        critical.display(viewModel.critical)
        restoreDefaults.title = viewModel.restoreDefaultsTitle
        section.footer.stringValue = viewModel.footer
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
        slider.numberOfTickMarks = 2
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
        value.stringValue = threshold.value
    }

    @objc private func changed() {
        onChange(slider.integerValue)
    }
}

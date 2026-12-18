import BrimCore
import Cocoa

/// The Privacy & data tab: text capture, then how long the history is kept, where it is, and deleting it.
final class DataSettingsView: NSView {
    var onCaptureText: (Bool) -> Void = { _ in }
    var onRetentionDays: (Int) -> Void = { _ in }
    var onShowStore: () -> Void {
        get { storedAt.onPress }
        set { storedAt.onPress = newValue }
    }
    var onDeleteAll: () -> Void = {}
    /// Asks the user to confirm, calling back only once they do.
    var confirm: (SettingsViewModel.Confirmation, @escaping () -> Void) -> Void = { _, _ in }

    let captureTitle = NSTextField.label("", .body)
    let captureDescription = NSTextField(wrappingLabelWithString: "")
    let captureSwitch = NSSwitch()
    var privacyHeader: NSTextField { privacy.header }
    var privacyFooter: NSTextField { privacy.footer }
    var dataHeader: NSTextField { section.header }
    let retentionTitle = NSTextField.label("", .body)
    let retentionValue = NSTextField.label("", .body)
    let stepper = NSStepper()
    let storedAtTitle = NSTextField.label("", .body)
    let storedAt = LinkLabel()
    let restoredTitle = NSTextField.label("", .body)
    let restoredValue = NSTextField.label("", .body, color: .secondaryLabelColor)
    let deleteAll = ActionButton(title: "")
    /// The restored counts' row, hidden when a launch restored nothing.
    var restoredRow: NSView { section.row(for: restoredLine) }
    private let restoredLine: NSStackView
    private let privacy: SettingsFormSection
    private let section: SettingsFormSection
    private var confirmation: SettingsViewModel.Confirmation?

    init() {
        restoredLine = NSStackView.settingsRow([restoredTitle, restoredValue])
        privacy = SettingsFormSection(
            rows: [NSStackView.settingsTitle(captureTitle, description: captureDescription, control: captureSwitch)], header: true, footer: true)
        section = SettingsFormSection(
            rows: [
                NSStackView.settingsRow([retentionTitle, retentionValue, stepper], leading: 2),
                NSStackView.settingsRow([storedAtTitle, storedAt]),
                restoredLine,
                NSStackView.settingsRow([deleteAll]),
            ],
            header: true)
        super.init(frame: .zero)
        captureSwitch.controlSize = .mini
        captureSwitch.target = self
        captureSwitch.action = #selector(switched)
        stepper.increment = 1
        stepper.valueWraps = false
        stepper.target = self
        stepper.action = #selector(stepped)
        storedAtTitle.setContentCompressionResistancePriority(.required, for: .horizontal)
        // A wrapping label needs a width to wrap at before layout gives it one, or it may draw nothing.
        storedAt.preferredMaxLayoutWidth = SettingsFormPage.width - 160
        restoredTitle.setContentCompressionResistancePriority(.required, for: .horizontal)
        deleteAll.onPress = { [weak self] in self?.askToDelete() }
        addPinned(SettingsFormPage(sections: [privacy, section]))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: SettingsViewModel.Data) {
        privacy.header.stringValue = viewModel.privacyTitle
        privacy.footer.stringValue = viewModel.footer
        captureTitle.stringValue = viewModel.captureTitle
        captureDescription.stringValue = viewModel.captureDescription
        captureSwitch.state = viewModel.captureEnabled ? .on : .off
        captureSwitch.setAccessibilityLabel(viewModel.captureTitle)
        section.header.stringValue = viewModel.title
        retentionTitle.stringValue = viewModel.retention.title
        retentionValue.stringValue = viewModel.retention.text
        stepper.minValue = Double(viewModel.retention.range.lowerBound)
        stepper.maxValue = Double(viewModel.retention.range.upperBound)
        stepper.integerValue = viewModel.retention.number
        stepper.setAccessibilityLabel(viewModel.retention.title)
        storedAtTitle.stringValue = viewModel.storedAtTitle
        storedAt.stringValue = viewModel.storedAt
        storedAt.toolTip = viewModel.storedAtHelp
        restoredRow.isHidden = viewModel.restored == nil
        restoredTitle.stringValue = viewModel.restored?.title ?? ""
        restoredValue.stringValue = viewModel.restored?.value ?? ""
        deleteAll.title = viewModel.deleteTitle
        confirmation = viewModel.confirmation
    }

    @objc private func switched() {
        onCaptureText(captureSwitch.state == .on)
    }

    @objc private func stepped() {
        onRetentionDays(stepper.integerValue)
    }

    private func askToDelete() {
        guard let confirmation else { return }
        confirm(confirmation) { [weak self] in self?.onDeleteAll() }
    }
}

/// Wrapping text in the link colour that acts when clicked.
final class LinkLabel: NSTextField {
    var onPress: () -> Void = {}

    init() {
        super.init(frame: .zero)
        isEditable = false
        isSelectable = false
        isBordered = false
        drawsBackground = false
        textColor = .linkColor
        alignment = .right
        lineBreakMode = .byWordWrapping
        maximumNumberOfLines = 0
        cell?.wraps = true
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setAccessibilityRole(.link)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseDown(with event: NSEvent) {
        onPress()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }
}
